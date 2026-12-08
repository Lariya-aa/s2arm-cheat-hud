import Foundation
import Combine
import AppKit
import Darwin

enum ToastKind {
    case success
    case warning
    case info
}

struct ToastMessage: Equatable {
    let text: String
    let kind: ToastKind
}

enum NavItem: Equatable, Identifiable {
    case ootRupeeInjector
    case ootAmmo(OoTQuickItem)
    case cheatToggle(CheatItem)

    var id: String {
        switch self {
        case .ootRupeeInjector: return "oot.rupees"
        case .ootAmmo(let item): return "oot.ammo.\(item.id)"
        case .cheatToggle(let c): return "cheat.\(c.key)"
        }
    }
}

final class CheatStore: ObservableObject {
    static let oneShotFileName = "_oneshot.txt"
    static let oneShotEntryName = "HUD_ONESHOT"
    static let oneShotKey = "_oneshot.txt/HUD_ONESHOT"
    static let rewriteSuffix = "-s2arm.txt"
    private static let languageKey = "s2arm.interfaceLanguage"

    private(set) var languageOverride: HUDLanguage?
    @Published private(set) var localization: HUDLocalization

    @Published var libraryURL: URL
    @Published var games: [GameEntry] = []
    @Published var selectedGameID: String = "" {
        didSet {
            if oldValue != selectedGameID {
                oneShotWorkItem?.cancel()
                isFiringOneShot = false
                cleanupLeftoverOneShot(forGameID: oldValue)
                enabledKeys = []
                reloadCurrentGameCheats()
            }
        }
    }

    /// The game S2Arm is running right now, if it is one of `games`.
    @Published var runningGameID: String? = nil
    private var followedHost: pid_t? = nil
    private var pollTicks = 0

    @Published var cheatItems: [CheatItem] = []
    @Published var collapsedFiles: Set<String> = []
    @Published var enabledKeys: Set<String> = []
    @Published var statusMap: [String: String] = [:]

    // OoT Custom Rupee Injector state (defaults to 200 for Adult's Wallet)
    @Published var rupeeTarget: Int = 200
    @Published var showAmmoSection: Bool = true
    @Published var isFiringOneShot: Bool = false
    @Published var toast: ToastMessage? = nil

    // Gamepad / Keyboard navigation index
    @Published var selectedNavIndex: Int = 0
    @Published var isPanelVisible: Bool = false

    private var statusPollTimer: Timer?
    private var oneShotWorkItem: DispatchWorkItem?
    private var toastClearWorkItem: DispatchWorkItem?

    var currentGame: GameEntry? {
        games.first(where: { $0.id == selectedGameID })
    }

    var navItems: [NavItem] {
        var items: [NavItem] = []
        if let game = currentGame, game.isOcarinaOfTimeRemake {
            items.append(.ootRupeeInjector)
            if showAmmoSection {
                for ammo in OoTRemakePresets.ammoItems {
                    items.append(.ootAmmo(ammo))
                }
            }
        }
        for c in cheatItems where !collapsedFiles.contains(c.file) {
            items.append(.cheatToggle(c))
        }
        return items
    }

    /// Cheat entries grouped by source file, in file order.
    var cheatSections: [(file: String, items: [CheatItem])] {
        var out: [(file: String, items: [CheatItem])] = []
        for c in cheatItems {
            if out.last?.file == c.file { out[out.count - 1].items.append(c) } else { out.append((c.file, [c])) }
        }
        return out
    }

    func toggleFileCollapsed(_ file: String) {
        if collapsedFiles.contains(file) { collapsedFiles.remove(file) } else { collapsedFiles.insert(file) }
        UserDefaults.standard.set(collapsedFiles.sorted(), forKey: "s2arm.collapsed.\(selectedGameID)")
        selectedNavIndex = min(selectedNavIndex, max(0, navItems.count - 1))
    }

    init() {
        let languageOverride = UserDefaults.standard.string(forKey: Self.languageKey).flatMap(HUDLanguage.init(rawValue:))
        self.languageOverride = languageOverride
        self.localization = HUDLocalization(language: languageOverride ?? .preferred(for: Locale.preferredLanguages))
        self.libraryURL = Self.locateLibrary()
        reloadGames()
        startStatusPolling()
    }

    func setLanguage(_ language: HUDLanguage?) {
        guard languageOverride != language else { return }
        languageOverride = language
        UserDefaults.standard.set(language?.rawValue, forKey: Self.languageKey)
        localization = HUDLocalization(language: language ?? .preferred(for: Locale.preferredLanguages))
        toastClearWorkItem?.cancel()
        toast = nil
    }

    /// Library root = the first candidate that contains `games/`: the `S2ARM_LIBRARY` variable, the folder picked in
    /// this app, then the library S2Arm itself is set up with (its preferences.json / library-index.json).
    private static func locateLibrary() -> URL {
        let fm = FileManager.default
        let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?.appendingPathComponent("S2Arm")
        func settings(_ file: String) -> [String: Any] {
            guard let url = support?.appendingPathComponent(file), let data = try? Data(contentsOf: url) else { return [:] }
            return ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any]) ?? [:]
        }
        var candidates: [String?] = [
            ProcessInfo.processInfo.environment["S2ARM_LIBRARY"],
            UserDefaults.standard.string(forKey: "s2arm.libraryPath"),
            settings("preferences.json")["library"] as? String
        ]
        for location in (settings("library-index.json")["locations"] as? [[String: Any]]) ?? [] {
            candidates.append(location["path"] as? String)
        }
        let paths = candidates.compactMap { $0 }.filter { !$0.isEmpty }
        let chosen = paths.first(where: { fm.fileExists(atPath: $0 + "/games") }) ?? paths.first ?? NSHomeDirectory()
        return URL(fileURLWithPath: chosen, isDirectory: true)
    }

    /// S2Arm can keep games in several storage locations (other disks), each with its own `games/` folder. They are
    /// listed in its library-index.json, the main library first. They only count when that list names this library.
    private static func storageLocations(of library: URL) -> [URL] {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        guard let url = support?.appendingPathComponent("S2Arm/library-index.json"), let data = try? Data(contentsOf: url),
              let index = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return [library] }
        let listed = ((index["locations"] as? [[String: Any]]) ?? []).compactMap { $0["path"] as? String }
            .filter { !$0.isEmpty }.map { URL(fileURLWithPath: $0, isDirectory: true) }
        let here = library.resolvingSymlinksInPath().path
        guard listed.contains(where: { $0.resolvingSymlinksInPath().path == here }) else { return [library] }
        return [library] + listed.filter { $0.resolvingSymlinksInPath().path != here }
    }

    deinit {
        statusPollTimer?.invalidate()
        cleanupAllOneShots()
    }

    func chooseLibraryFolder() {
        let panel = NSOpenPanel()
        panel.title = localization("library.pickerTitle")
        panel.prompt = localization("library.choose")
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = libraryURL
        if panel.runModal() == .OK, let url = panel.url {
            let adjusted = url.lastPathComponent == "games" ? url.deletingLastPathComponent() : url
            libraryURL = adjusted
            UserDefaults.standard.set(adjusted.path, forKey: "s2arm.libraryPath")
            reloadGames()
        }
    }

    func reloadGames() {
        let fm = FileManager.default
        // The library first, then S2Arm's other storage locations; by name inside each, so that a title found twice
        // resolves to the same folder every time.
        var folders: [URL] = []
        for root in Self.storageLocations(of: libraryURL) {
            folders += ((try? fm.contentsOfDirectory(
                at: root.appendingPathComponent("games", isDirectory: true),
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            )) ?? []).sorted { $0.lastPathComponent < $1.lastPathComponent }
        }

        var discovered: [GameEntry] = []
        for folder in folders {
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: folder.path, isDirectory: &isDir), isDir.boolValue else { continue }
            let gameJsonURL = folder.appendingPathComponent("game.json")
            guard let data = try? Data(contentsOf: gameJsonURL),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let gid = (obj["id"] as? String)?.uppercased(), !gid.isEmpty,
                  !discovered.contains(where: { $0.id == gid }) else {
                continue
            }
            let cheatsDir = folder.appendingPathComponent("cheats", isDirectory: true)
            let lastActive = Self.detectLastActive(gameFolder: folder, cheatsFolder: cheatsDir)
            discovered.append(GameEntry(
                id: gid,
                name: folder.lastPathComponent,
                folderURL: folder,
                cheatsURL: cheatsDir,
                lastActive: lastActive
            ))
        }

        // Last played first; games never played follow in name order.
        discovered.sort {
            $0.lastActive != $1.lastActive
                ? $0.lastActive > $1.lastActive
                : $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
        games = discovered

        if !discovered.contains(where: { $0.id == selectedGameID }) {
            selectedGameID = discovered.first?.id ?? ""
        } else {
            reloadCurrentGameCheats()
        }
        followRunningGame()

        cleanupAllOneShots()
    }

    /// Switches to the game S2Arm is running. It does so once per game process, so that picking another game by hand
    /// afterwards sticks until a game is started again.
    func followRunningGame() {
        var running: (id: String, pid: pid_t)? = nil
        for host in Self.gameHosts() {
            let images = host.arguments.map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().path }
            let game = games.first(where: { game in
                let folder = game.folderURL.resolvingSymlinksInPath().path + "/"
                return images.contains { $0.hasPrefix(folder) }
            })
            // With several game processes, the newest one (highest pid) wins.
            if let game, host.pid > (running?.pid ?? 0) { running = (game.id, host.pid) }
        }
        if runningGameID != running?.id { runningGameID = running?.id }
        if let running, running.pid != followedHost, !isFiringOneShot {
            if selectedGameID == running.id {
                reloadCurrentGameCheats()
            } else {
                selectedGameID = running.id
            }
        }
        if running == nil || !isFiringOneShot { followedHost = running?.pid }
    }

    /// Every running `s2arm-host`, S2Arm's game process, with its arguments. It is started with the path of the game's
    /// `image/mac` folder, which is how the running game is recognised.
    private static func gameHosts() -> [(pid: pid_t, arguments: [String])] {
        var pids = [pid_t](repeating: 0, count: 8192)
        let count = Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.stride)))
        var hosts: [(pid: pid_t, arguments: [String])] = []
        for pid in pids.prefix(max(0, count)) where pid > 0 {
            var name = [CChar](repeating: 0, count: 64)
            guard proc_name(pid, &name, UInt32(name.count)) > 0, String(cString: name) == "s2arm-host" else { continue }
            // KERN_PROCARGS2: argc, executable path, NUL padding, then argc NUL-terminated arguments.
            var mib = [CTL_KERN, KERN_PROCARGS2, pid]
            var size = 0
            guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > MemoryLayout<Int32>.size else { continue }
            var buffer = [UInt8](repeating: 0, count: size)
            guard sysctl(&mib, 3, &buffer, &size, nil, 0) == 0, size > MemoryLayout<Int32>.size else { continue }
            let argc = Int(buffer.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) })
            var i = MemoryLayout<Int32>.size
            while i < size, buffer[i] != 0 { i += 1 }
            while i < size, buffer[i] == 0 { i += 1 }
            var arguments: [String] = []
            var found = 0
            while found < argc, i < size {
                let start = i
                while i < size, buffer[i] != 0 { i += 1 }
                if found > 0 { arguments.append(String(decoding: buffer[start..<i], as: UTF8.self)) }
                found += 1
                i += 1
            }
            hosts.append((pid, arguments))
        }
        return hosts
    }

    func reloadCurrentGameCheats() {
        guard let index = games.firstIndex(where: { $0.id == selectedGameID }) else {
            cheatItems = []
            enabledKeys = []
            statusMap = [:]
            return
        }

        var game = games[index]
        game.buildID = Self.detectMainBuildID(for: game, library: libraryURL)
        game.codeEnd = Self.detectCodeEnd(gameFolder: game.folderURL)
        game.packedIndex = Self.readPackedIndex(gameFolder: game.folderURL)
        if games[index] != game { games[index] = game }

        let fm = FileManager.default
        let files = ((try? fm.contentsOfDirectory(atPath: game.cheatsURL.path))?.sorted() ?? []).filter {
            $0.lowercased().hasSuffix(".txt") && !$0.hasPrefix("._") && !$0.hasPrefix("_")
                && $0 != "enabled.txt" && $0 != "status.txt"
        }
        // "<stem>-s2arm.txt" is tools/normalize_cheats.py's S2Arm-ready rewrite of "<stem>.txt": show it instead of the original.
        let rewritten = Set(files.filter { $0.hasSuffix(Self.rewriteSuffix) }.map { String($0.dropLast(Self.rewriteSuffix.count)) + ".txt" })
        let sources = Self.readJSONObject(at: game.cheatsURL.appendingPathComponent("sources.json"))
        var parsedItems: [CheatItem] = []

        for file in files where !rewritten.contains(file) {
            let url = game.cheatsURL.appendingPathComponent(file)
            guard let content = try? String(contentsOf: url, encoding: .utf8) else { continue }
            let want = Self.cheatBuildID(fileName: file, text: content)
            let mismatch = want.map { !game.buildID.isEmpty && $0 != game.buildID } ?? false
            let original = file.hasSuffix(Self.rewriteSuffix) ? String(file.dropLast(Self.rewriteSuffix.count)) + ".txt" : file
            let source = (sources[file] ?? sources[original]) as? [String: Any]
            if mismatch && source?["from"] as? String == "library" { continue }
            parsedItems.append(contentsOf: Self.parseAtmosphereCheats(
                fileName: file, text: content, codeEnd: game.codeEnd, packed: game.packedIndex, isBuildMismatch: mismatch
            ))
        }

        cheatItems = parsedItems
        collapsedFiles = Set(UserDefaults.standard.stringArray(forKey: "s2arm.collapsed.\(game.id)") ?? [])
        refreshStatusOnly()

        let maxIdx = max(0, navItems.count - 1)
        if selectedNavIndex > maxIdx {
            selectedNavIndex = maxIdx
        }
    }

    func refreshStatusOnly() {
        guard let game = currentGame else { return }
        if let diskEnabled = try? readEnabledSet(in: game.cheatsURL).subtracting([Self.oneShotKey]), diskEnabled != enabledKeys {
            enabledKeys = diskEnabled
        }
        let statusURL = game.cheatsURL.appendingPathComponent("status.txt")
        let text = (try? String(contentsOf: statusURL, encoding: .utf8)) ?? ""
        var next: [String: String] = [:]
        for line in text.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: "\t", maxSplits: 1).map(String.init)
            if parts.count == 2 {
                next[parts[0]] = parts[1]
            }
        }
        if next != statusMap {
            statusMap = next
        }
    }

    // MARK: - Persistent Toggle

    func isEnabled(_ item: CheatItem) -> Bool {
        enabledKeys.contains(item.key)
    }

    func displayStatus(for item: CheatItem) -> String {
        if item.isBuildMismatch { return "版本不符" }
        let status = statusMap[item.key] ?? "关"
        let on = isEnabled(item)
        if (on && status == "关") || (!on && status.hasPrefix("生效中")) { return "等待生效…" }
        return status
    }

    func toggleCheat(_ item: CheatItem) {
        guard let game = currentGame, let item = cheatItems.first(where: { $0.key == item.key }) else { return }
        let turningOn = !isEnabled(item)
        let name = item.displayName(using: localization)
        if turningOn && !item.isUsable {
            let key = item.isBuildMismatch ? "toast.toggleMismatch" : "toast.toggleUnpacked"
            showToast(localization(key, name), kind: .warning, duration: 4.0)
            return
        }

        var turnedOff: [String] = []
        do {
            let next = try updateEnabledSet(in: game.cheatsURL) { next in
                if turningOn {
                    next.insert(item.key)
                    for other in item.exclusiveWith where next.remove("\(item.file)/\(other)") != nil {
                        turnedOff.append(other)
                    }
                } else {
                    next.remove(item.key)
                }
            }
            enabledKeys = next.subtracting([Self.oneShotKey])
            if !turnedOff.isEmpty {
                let alternatives = turnedOff.map { other in
                    let title = cheatItems.first { $0.file == item.file && $0.name == other }?
                        .displayName(using: localization) ?? other
                    return localization("toast.quotedCheat", title)
                }.joined(separator: localization("toast.cheatSeparator"))
                showToast(localization("toast.enabledExclusive", name, alternatives), kind: .info)
            } else {
                showToast(localization(turningOn ? "toast.enabled" : "toast.disabled", name), kind: .info)
            }
        } catch {
            let error = error as NSError
            let busy = error.domain == NSPOSIXErrorDomain && error.code == Int(EWOULDBLOCK)
            let message = busy ? localization("toast.switchBusy") : localization("toast.saveFailed", error.localizedDescription)
            showToast(message, kind: .warning)
        }
    }

    // MARK: - One-Shot Manual Trigger (Write Once -> Verify via status.txt -> Auto Disconnect)

    func adjustRupeeTarget(delta: Int) {
        rupeeTarget = max(0, min(9999, rupeeTarget + delta))
    }

    func cycleRupeePreset(forward: Bool) {
        let tiers = OoTRemakePresets.rupeeWalletTiers.map(\.value)
        if let idx = tiers.firstIndex(of: rupeeTarget) {
            let nextIdx = forward ? min(tiers.count - 1, idx + 1) : max(0, idx - 1)
            rupeeTarget = tiers[nextIdx]
        } else {
            rupeeTarget = forward ? (tiers.first(where: { $0 > rupeeTarget }) ?? 9999)
                                  : (tiers.last(where: { $0 < rupeeTarget }) ?? 99)
        }
    }

    func fireOoTRupeeOneShot() {
        guard let game = currentGame, game.isOcarinaOfTimeRemake else { return }
        let bid = game.buildID.isEmpty ? OoTRemakePresets.buildID : game.buildID
        let content = OoTRemakePresets.buildOneShotFileContent(
            bid: bid,
            entryName: Self.oneShotEntryName,
            offset: OoTRemakePresets.rupeeOffset,
            value: UInt32(clamping: rupeeTarget)
        )
        executeOneShotFile(in: game, content: content) { [rupeeTarget] localization in
            localization("oot.rupees.result", rupeeTarget)
        }
    }

    func fireOoTAmmoOneShot(_ item: OoTQuickItem) {
        guard let game = currentGame, game.isOcarinaOfTimeRemake else { return }
        let bid = game.buildID.isEmpty ? OoTRemakePresets.buildID : game.buildID
        let content = OoTRemakePresets.buildOneShotFileContent(
            bid: bid,
            entryName: Self.oneShotEntryName,
            offset: item.gdIntOffset,
            value: item.defaultAmount
        )
        executeOneShotFile(in: game, content: content) { localization in
            localization("oot.ammo.result", localization(item.titleKey), Int(item.defaultAmount))
        }
    }

    func fireCheatItemPulse(_ item: CheatItem) {
        guard let game = currentGame, let item = cheatItems.first(where: { $0.key == item.key }),
              item.supportsOneShotPulse else { return }
        let bidHeader = game.buildID.isEmpty ? "[HUD OneShot]" : "[HUD OneShot BID=\(game.buildID)]"
        let body = ([bidHeader, "", "[\(Self.oneShotEntryName)]"] + item.lines).joined(separator: "\n") + "\n"
        executeOneShotFile(in: game, content: body) { item.displayName(using: $0) }
    }

    private func executeOneShotFile(in game: GameEntry, content: String, label: @escaping (HUDLocalization) -> String) {
        guard !isFiringOneShot else { return }

        let cheatsDir = game.cheatsURL
        let oneShotURL = cheatsDir.appendingPathComponent(Self.oneShotFileName)
        let statusURL = cheatsDir.appendingPathComponent("status.txt")
        let startTime = Date()
        let prevMtime = Self.fileMtime(statusURL)

        var staged = false
        do {
            try FileManager.default.createDirectory(at: cheatsDir, withIntermediateDirectories: true)
            _ = try updateEnabledSet(in: cheatsDir) { enabled in
                try Self.atomicWrite(content, to: oneShotURL)
                staged = true
                enabled.insert(Self.oneShotKey)
            }
        } catch {
            if staged { try? FileManager.default.removeItem(at: oneShotURL) }
            showToast(localization("toast.oneShotStartFailed", error.localizedDescription), kind: .warning)
            return
        }

        isFiringOneShot = true
        showToast(localization("toast.oneShotRunning", label(localization)), kind: .info, duration: 3.0)
        pollOneShotCompletion(
            cheatsDir: cheatsDir,
            statusURL: statusURL,
            prevMtime: prevMtime,
            startTime: startTime,
            seenReloadAt: nil,
            label: label
        )
    }

    private func pollOneShotCompletion(
        cheatsDir: URL,
        statusURL: URL,
        prevMtime: Date?,
        startTime: Date,
        seenReloadAt: Date?,
        label: @escaping (HUDLocalization) -> String
    ) {
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            let now = Date()
            let elapsed = now.timeIntervalSince(startTime)

            let currentMtime = Self.fileMtime(statusURL)
            let statusText = (try? String(contentsOf: statusURL, encoding: .utf8)) ?? ""
            var oneShotStatus: String? = nil
            for line in statusText.split(whereSeparator: \.isNewline) {
                let parts = line.split(separator: "\t", maxSplits: 1).map(String.init)
                if parts.count == 2, parts[0] == Self.oneShotKey {
                    oneShotStatus = parts[1]
                    break
                }
            }

            let mtimeAdvanced = (currentMtime != nil && currentMtime != prevMtime)
            // "关" = the loader reloaded between our _oneshot.txt and enabled.txt writes; its next reload enables the entry, keep waiting.
            if let st = oneShotStatus, st != "关", mtimeAdvanced || seenReloadAt != nil {
                let firstSeen = seenReloadAt ?? now
                // Wait 180 ms after Cheats.cs reloads _oneshot.txt so at least 2 ticks (83 ms each) execute
                // and any unmapped-address fallback to "地址未就绪" has already flushed to status.txt.
                if now.timeIntervalSince(firstSeen) >= 0.18 {
                    self.cleanupOneShotFiles(in: cheatsDir)
                    self.isFiringOneShot = false
                    self.refreshStatusOnly()
                    if st == "生效中" {
                        self.showToast(self.localization("toast.oneShotSucceeded", label(self.localization)), kind: .success, duration: 3.5)
                    } else if st == "地址未就绪" {
                        self.showToast(self.localization("toast.saveNotReady"), kind: .warning, duration: 4.0)
                    } else {
                        self.showToast(self.localization("toast.oneShotStatus", self.localization.status(st)), kind: .warning, duration: 4.0)
                    }
                    return
                } else {
                    self.pollOneShotCompletion(
                        cheatsDir: cheatsDir,
                        statusURL: statusURL,
                        prevMtime: prevMtime,
                        startTime: startTime,
                        seenReloadAt: firstSeen,
                        label: label
                    )
                    return
                }
            }

            if elapsed >= 2.3 {
                self.cleanupOneShotFiles(in: cheatsDir)
                self.isFiringOneShot = false
                self.showToast(self.localization("toast.gameUnresponsive"), kind: .warning, duration: 4.0)
                return
            }

            self.pollOneShotCompletion(
                cheatsDir: cheatsDir,
                statusURL: statusURL,
                prevMtime: prevMtime,
                startTime: startTime,
                seenReloadAt: nil,
                label: label
            )
        }
        oneShotWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.09, execute: work)
    }

    // MARK: - Gamepad Navigation Actions

    func moveSelection(delta: Int) {
        let items = navItems
        guard !items.isEmpty else { return }
        selectedNavIndex = (selectedNavIndex + delta + items.count) % items.count
    }

    func adjustSelectedHorizontal(forward: Bool) {
        let items = navItems
        guard items.indices.contains(selectedNavIndex) else { return }
        if case .ootRupeeInjector = items[selectedNavIndex] {
            adjustRupeeTarget(delta: forward ? 10 : -10)
        }
    }

    func cycleSelectedPreset(forward: Bool) {
        let items = navItems
        guard items.indices.contains(selectedNavIndex) else { return }
        if case .ootRupeeInjector = items[selectedNavIndex] {
            cycleRupeePreset(forward: forward)
        }
    }

    func activateSelected() {
        let items = navItems
        guard items.indices.contains(selectedNavIndex) else { return }
        switch items[selectedNavIndex] {
        case .ootRupeeInjector:
            fireOoTRupeeOneShot()
        case .ootAmmo(let ammo):
            fireOoTAmmoOneShot(ammo)
        case .cheatToggle(let cheat):
            toggleCheat(cheat)
        }
    }

    // MARK: - Cleanup & File Helpers

    func showToast(_ text: String, kind: ToastKind, duration: TimeInterval = 2.8) {
        toastClearWorkItem?.cancel()
        toast = ToastMessage(text: text, kind: kind)
        let clear = DispatchWorkItem { [weak self] in
            if self?.toast?.text == text {
                self?.toast = nil
            }
        }
        toastClearWorkItem = clear
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: clear)
    }

    private func startStatusPolling() {
        statusPollTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let self, self.isPanelVisible else { return }
            self.pollTicks += 1
            if self.pollTicks % 4 == 0 { self.followRunningGame() }   // every 2 s: a game started while the panel is open
            self.refreshStatusOnly()
        }
    }

    private func cleanupLeftoverOneShot(forGameID gid: String) {
        guard let g = games.first(where: { $0.id == gid }) else { return }
        cleanupOneShotFiles(in: g.cheatsURL)
    }

    func cleanupAllOneShots() {
        oneShotWorkItem?.cancel()
        // The cancelled poll never runs its completion, so release the buttons here.
        if isFiringOneShot { isFiringOneShot = false }
        for g in games {
            cleanupOneShotFiles(in: g.cheatsURL)
        }
    }

    private func cleanupOneShotFiles(in cheatsDir: URL) {
        let oneShotURL = cheatsDir.appendingPathComponent(Self.oneShotFileName)
        try? FileManager.default.removeItem(at: oneShotURL)
        guard (try? readEnabledSet(in: cheatsDir).contains(Self.oneShotKey)) == true else { return }
        _ = try? updateEnabledSet(in: cheatsDir) { $0.remove(Self.oneShotKey) }
    }

    private func readEnabledSet(in cheatsDir: URL) throws -> Set<String> {
        let url = cheatsDir.appendingPathComponent("enabled.txt")
        do {
            let text = try String(contentsOf: url, encoding: .utf8)
            return Set(text.split(whereSeparator: \.isNewline).map(String.init))
        } catch CocoaError.fileReadNoSuchFile {
            return []
        }
    }

    private func updateEnabledSet(in cheatsDir: URL, _ change: (inout Set<String>) throws -> Void) throws -> Set<String> {
        // Use the same flock as the launcher and in-game panel, including the read before the atomic write.
        let lock = cheatsDir.appendingPathComponent(".enabled.lock")
        let fd = open(lock.path, O_CREAT | O_WRONLY | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
        defer { close(fd) }
        var attempts = 0
        while flock(fd, LOCK_EX | LOCK_NB) == -1 {
            let code = errno
            guard (code == EWOULDBLOCK || code == EINTR), attempts < 10 else {
                throw NSError(domain: NSPOSIXErrorDomain, code: Int(code))
            }
            attempts += 1
            usleep(10_000)
        }

        let before = try readEnabledSet(in: cheatsDir)
        var after = before
        try change(&after)
        if after != before {
            let body = after.sorted().joined(separator: "\n") + (after.isEmpty ? "" : "\n")
            try Self.atomicWrite(body, to: cheatsDir.appendingPathComponent("enabled.txt"))
        }
        return after
    }

    private static func atomicWrite(_ text: String, to url: URL) throws {
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    private static func fileMtime(_ url: URL) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
    }

    /// When the game was last played: S2Arm's playtime.json, or the last time its cheat thread wrote status.txt.
    /// game.json is not a sign of play — S2Arm rewrites it whenever it prepares a game.
    private static func detectLastActive(gameFolder: URL, cheatsFolder: URL) -> Date {
        var dates: [Date] = []
        if let data = try? Data(contentsOf: gameFolder.appendingPathComponent("playtime.json")),
           let info = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
           let played = (info["lastPlayed"] as? NSNumber)?.doubleValue, played > 0 {
            dates.append(Date(timeIntervalSince1970: played))
        }
        if let written = fileMtime(cheatsFolder.appendingPathComponent("status.txt")) { dates.append(written) }
        return dates.max() ?? .distantPast
    }

    private static func readJSONObject(at url: URL) -> [String: Any] {
        guard let data = try? Data(contentsOf: url) else { return [:] }
        return ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any]) ?? [:]
    }

    private static func detectMainBuildID(for game: GameEntry, library: URL) -> String {
        let candidates = [
            game.folderURL.appendingPathComponent("image/mac/exefs/main"),
            library.appendingPathComponent(".programs/\(game.id)/original-exefs/main")
        ]
        for url in candidates {
            guard let fh = try? FileHandle(forReadingFrom: url) else { continue }
            defer { try? fh.close() }
            guard let header = try? fh.read(upToCount: 0x48), header.count == 0x48,
                  header.prefix(4) == Data("NSO0".utf8) else { continue }
            return header[0x40..<0x48].map { String(format: "%02X", $0) }.joined()
        }
        let info = readJSONObject(at: game.folderURL.appendingPathComponent("game.json"))
        let ios = info["ios"] as? [String: Any]
        return buildPrefix(ios?["mainBid"] as? String ?? "") ?? ""
    }

    private static func buildPrefix(_ value: String) -> String? {
        let prefix = value.prefix(16)
        guard prefix.count == 16, prefix.allSatisfy({ $0.isASCII && $0.isHexDigit }) else { return nil }
        return prefix.uppercased()
    }

    private static func cheatBuildID(fileName: String, text: String) -> String? {
        let firstLine = String(text.prefix { !$0.isNewline })
        if let range = firstLine.range(of: #"BID\s*=\s*[0-9A-F]{16}"#, options: [.regularExpression, .caseInsensitive]) {
            return firstLine[range].suffix(16).uppercased()
        }
        let stem = fileName.prefix { $0 != "." }
        return stem.count == 16 ? buildPrefix(String(stem)) : nil
    }

    /// Main NSO header +0x24 = `.rodata` memory offset; everything below is code plus the padding cheats use as code caves.
    private static func detectCodeEnd(gameFolder: URL) -> UInt64? {
        guard let fh = try? FileHandle(forReadingFrom: gameFolder.appendingPathComponent("image/mac/exefs/main")) else { return nil }
        defer { try? fh.close() }
        guard let head = try? fh.read(upToCount: 0x28), head.count == 0x28, head.prefix(4) == Data("NSO0".utf8) else { return nil }
        return UInt64(head[0x24]) | UInt64(head[0x25]) << 8 | UInt64(head[0x26]) << 16 | UInt64(head[0x27]) << 24
    }

    /// What S2Arm compiled into the package. image/mac/cpatch.tsv: column 0 id ("cheat:<file hash>:<n>"), 4 entry name,
    /// 6 source file. image/mac/cpatch_rows.tsv: one row per patched word, "p" = a patch inside real game code.
    /// A file with no "p" row got only its code caves compiled and nothing jumps into them, so none of it counts.
    /// The packer compiles a held-button entry under "@hold:<32 hex digits of the SHA-256 of its text>:<entry name>";
    /// the hash says which source text the package was built from.
    private static func readPackedIndex(gameFolder: URL) -> PackedIndex? {
        let dir = gameFolder.appendingPathComponent("image/mac")
        guard let table = try? String(contentsOf: dir.appendingPathComponent("cpatch.tsv"), encoding: .utf8) else { return nil }
        func fileHash(_ id: Substring) -> String { id.split(separator: ":").prefix(2).joined(separator: ":") }
        var hooked: Set<String> = []
        for line in ((try? String(contentsOf: dir.appendingPathComponent("cpatch_rows.tsv"), encoding: .utf8)) ?? "").split(whereSeparator: \.isNewline)
        where line.hasPrefix("p\t") {
            if let id = line.range(of: "# cheat:").map({ line[$0.lowerBound...].dropFirst(2) }) { hooked.insert(fileHash(id)) }
        }
        var index = PackedIndex()
        for line in table.split(whereSeparator: \.isNewline) {
            let cols = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard cols.count > 6, cols[0].hasPrefix("cheat:"), hooked.contains(fileHash(cols[0])) else { continue }
            let file = String(cols[6])
            if let hold = PackedIndex.holdEntry(String(cols[4])) {
                index.holdHashes["\(file)/\(hold.name)", default: []].insert(hold.hash)
            } else {
                index.names.insert("\(file)/\(cols[4])")
            }
        }
        return index
    }

    private static func isHex8(_ w: String) -> Bool { w.count == 8 && w.allSatisfy(\.isHexDigit) }

    /// "0TMR00AA AAAAAAAA VVVVVVVV…" with M = 0: a plain store into the main module. Returns its offset and value.
    private static func mainStore(_ words: [String]) -> (addr: UInt64, value: String)? {
        guard words.count >= 3, let op = words.first.map(Array.init), op.count == 8, isHex8(words[0]), isHex8(words[1]),
              op[0] == "0", "1248".contains(op[1]), op[2] == "0", op[4] == "0", op[5] == "0",
              let addr = UInt64(String(op[6...7]) + words[1], radix: 16) else { return nil }
        return (addr, words[2...].joined())
    }

    static func parseAtmosphereCheats(fileName: String, text: String, codeEnd: UInt64?, packed: PackedIndex?, isBuildMismatch: Bool = false) -> [CheatItem] {
        struct Raw {
            var name: String
            var master: Bool
            var hasExplicitName: Bool
            var lines: [String] = []
            var parts: [[String]] = []   // the source blocks sharing this name; the packer hashes each one on its own
            var folder: String? = nil
        }

        var raws: [Raw] = []
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("//") || line.hasPrefix("#") { continue }
            if (line.hasPrefix("[") && line.hasSuffix("]")) || (line.hasPrefix("{") && line.hasSuffix("}")) {
                let isMaster = line.hasPrefix("{")
                let inner = String(line.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
                raws.append(Raw(name: inner.isEmpty ? (isMaster ? "主代码" : "未命名") : inner,
                                master: isMaster, hasExplicitName: !inner.isEmpty))
            } else {
                if raws.isEmpty { raws.append(Raw(name: "未命名", master: false, hasExplicitName: false)) }
                raws[raws.count - 1].lines.append(line.split(whereSeparator: \.isWhitespace).map { $0.uppercased() }.joined(separator: " "))
            }
        }

        // Breeze folders: "[Battle]" holding only 20000000 opens one, "[Battle end]" closes it. They are headings, not cheats.
        var folders: [String] = []
        var order: [String] = []
        var byName: [String: Raw] = [:]
        for var entry in raws where !entry.master {
            let isMarker = entry.lines.allSatisfy { $0.hasPrefix("20") && isHex8($0) }
            if isMarker {
                if entry.name.hasSuffix(" end") {
                    if let idx = folders.lastIndex(of: String(entry.name.dropLast(4))) { folders.removeSubrange(idx...) }
                } else if !entry.lines.isEmpty {
                    folders.append(entry.name)
                }
                continue
            }
            // The same name twice = two halves of one cheat (hook + cave, or code + pointer part); S2Arm switches them together.
            if byName[entry.name] != nil {
                byName[entry.name]!.lines.append(contentsOf: entry.lines)
                byName[entry.name]!.parts.append(entry.lines)
                if entry.hasExplicitName { byName[entry.name]!.hasExplicitName = true }
            } else {
                entry.folder = folders.isEmpty ? nil : folders.joined(separator: " › ")
                entry.parts = [entry.lines]
                byName[entry.name] = entry
                order.append(entry.name)
            }
        }
        // "[X (off)]" only restores the original instruction when X is unticked on a console.
        order.removeAll { $0.hasSuffix(" (off)") && byName[String($0.dropLast(6))] != nil }

        struct Facts {
            var shape: String
            var hasStore = false
            var codeStores: [UInt64: String] = [:]
            var keypress = false
        }
        var facts: [String: Facts] = [:]
        for name in order {
            var f = Facts(shape: "")
            var shape: [String] = []
            for line in byName[name]!.lines {
                let words = line.split(separator: " ").map(String.init)
                if let store = mainStore(words) {
                    f.hasStore = true
                    shape.append(words[0] + words[1])
                    if let end = codeEnd, store.addr < end { f.codeStores[store.addr] = store.value }
                } else if words[0].hasPrefix("6"), isHex8(words[0]) {
                    f.hasStore = true
                    shape.append(words[0])
                } else {
                    shape.append(line)
                    if words[0].hasPrefix("8"), isHex8(words[0]) { f.keypress = true }
                }
            }
            f.shape = shape.joined(separator: "|")
            facts[name] = f
        }

        // A "@hold:" entry is compiled from one piece of source text, so the package matches the source only while the
        // hash still matches it. Two blocks with the same name are hashed one by one as well: the packer may have
        // compiled them as two entries.
        func sourceHashes(_ raw: Raw) -> Set<String> {
            var hashes = Set([PackedIndex.sourceHash(raw.lines)])
            for part in raw.parts { hashes.insert(PackedIndex.sourceHash(part)) }
            return hashes
        }

        return order.map { name in
            let mine = facts[name]!
            // Alternatives: same instructions with other values (tiers), or two patches fighting over one code word.
            let rivals = order.filter { other in
                guard other != name, let theirs = facts[other] else { return false }
                if mine.hasStore && mine.shape == theirs.shape { return true }
                return mine.codeStores.contains { theirs.codeStores[$0.key] != nil && theirs.codeStores[$0.key] != $0.value }
            }
            return CheatItem(
                file: fileName,
                name: name,
                hasExplicitName: byName[name]!.hasExplicitName,
                lines: byName[name]!.lines,
                folder: byName[name]!.folder,
                isCodePatch: !mine.codeStores.isEmpty,
                needsKeypress: mine.keypress,
                isPacked: packed?.contains(key: "\(fileName)/\(name)", sourceHashes: sourceHashes(byName[name]!)) ?? true,
                isBuildMismatch: isBuildMismatch,
                exclusiveWith: rivals
            )
        }
    }
}
