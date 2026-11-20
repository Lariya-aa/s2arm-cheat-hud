import Foundation
import Combine
import AppKit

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

    @Published var libraryURL: URL
    @Published var games: [GameEntry] = []
    @Published var selectedGameID: String = "" {
        didSet {
            if oldValue != selectedGameID {
                cleanupLeftoverOneShot(forGameID: oldValue)
                reloadCurrentGameCheats()
            }
        }
    }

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
        let fm = FileManager.default
        let envLib = ProcessInfo.processInfo.environment["S2ARM_LIBRARY"]
        let savedLib = UserDefaults.standard.string(forKey: "s2arm.libraryPath")
        let candidates = [
            envLib,
            savedLib,
            "/Volumes/MBP-SSD/Games/Nintendo/S2Arm",
            NSHomeDirectory() + "/Volumes/MBP-SSD/Games/Nintendo/S2Arm"
        ].compactMap { $0 }

        let chosen = candidates.first(where: { fm.fileExists(atPath: $0 + "/games") })
            ?? "/Volumes/MBP-SSD/Games/Nintendo/S2Arm"
        self.libraryURL = URL(fileURLWithPath: chosen, isDirectory: true)

        reloadGames()
        startStatusPolling()
    }

    deinit {
        statusPollTimer?.invalidate()
        cleanupAllOneShots()
    }

    func chooseLibraryFolder() {
        let panel = NSOpenPanel()
        panel.title = "选择 S2Arm 游戏库根目录（含 games 文件夹）"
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
        let gamesDir = libraryURL.appendingPathComponent("games", isDirectory: true)
        guard let folders = try? fm.contentsOfDirectory(
            at: gamesDir,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            games = []
            return
        }

        var discovered: [GameEntry] = []
        for folder in folders {
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: folder.path, isDirectory: &isDir), isDir.boolValue else { continue }
            let gameJsonURL = folder.appendingPathComponent("game.json")
            guard let data = try? Data(contentsOf: gameJsonURL),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let gid = (obj["id"] as? String)?.uppercased(), !gid.isEmpty else {
                continue
            }
            let cheatsDir = folder.appendingPathComponent("cheats", isDirectory: true)
            let bid = Self.detectMainBuildID(gameFolder: folder, cheatsFolder: cheatsDir)
            let lastActive = Self.detectLastActive(gameFolder: folder, cheatsFolder: cheatsDir)
            discovered.append(GameEntry(
                id: gid,
                name: folder.lastPathComponent,
                folderURL: folder,
                cheatsURL: cheatsDir,
                buildID: bid,
                lastActive: lastActive,
                codeEnd: Self.detectCodeEnd(gameFolder: folder),
                packedKeys: Self.readPackedKeys(gameFolder: folder)
            ))
        }

        discovered.sort { $0.lastActive > $1.lastActive }
        games = discovered

        if !discovered.contains(where: { $0.id == selectedGameID }) {
            selectedGameID = discovered.first?.id ?? ""
        } else {
            reloadCurrentGameCheats()
        }

        cleanupAllOneShots()
    }

    func reloadCurrentGameCheats() {
        guard let game = currentGame else {
            cheatItems = []
            enabledKeys = []
            statusMap = [:]
            return
        }

        let fm = FileManager.default
        try? fm.createDirectory(at: game.cheatsURL, withIntermediateDirectories: true)

        let files = ((try? fm.contentsOfDirectory(atPath: game.cheatsURL.path))?.sorted() ?? []).filter {
            $0.lowercased().hasSuffix(".txt") && !$0.hasPrefix("._") && !$0.hasPrefix("_")
                && $0 != "enabled.txt" && $0 != "status.txt"
        }
        // "<stem>-s2arm.txt" is tools/normalize_cheats.py's S2Arm-ready rewrite of "<stem>.txt": show it instead of the original.
        let rewritten = Set(files.filter { $0.hasSuffix(Self.rewriteSuffix) }.map { String($0.dropLast(Self.rewriteSuffix.count)) + ".txt" })
        var parsedItems: [CheatItem] = []

        for file in files where !rewritten.contains(file) {
            let url = game.cheatsURL.appendingPathComponent(file)
            guard let content = try? String(contentsOf: url, encoding: .utf8) else { continue }
            parsedItems.append(contentsOf: Self.parseAtmosphereCheats(
                fileName: file, text: content, codeEnd: game.codeEnd, packed: game.packedKeys
            ))
        }

        cheatItems = parsedItems
        collapsedFiles = Set(UserDefaults.standard.stringArray(forKey: "s2arm.collapsed.\(game.id)") ?? [])
        enabledKeys = readEnabledSet(in: game.cheatsURL)
        refreshStatusOnly()

        let maxIdx = max(0, navItems.count - 1)
        if selectedNavIndex > maxIdx {
            selectedNavIndex = maxIdx
        }
    }

    func refreshStatusOnly() {
        guard let game = currentGame else { return }
        let statusURL = game.cheatsURL.appendingPathComponent("status.txt")
        guard let text = try? String(contentsOf: statusURL, encoding: .utf8) else {
            if !statusMap.isEmpty { statusMap = [:] }
            return
        }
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
        // Keep enabledKeys in sync if modified externally by S2Arm launcher
        if !isFiringOneShot {
            let diskEnabled = readEnabledSet(in: game.cheatsURL).subtracting([Self.oneShotKey])
            if diskEnabled != enabledKeys {
                enabledKeys = diskEnabled
            }
        }
    }

    // MARK: - Persistent Toggle

    func isEnabled(_ item: CheatItem) -> Bool {
        enabledKeys.contains(item.key)
    }

    func toggleCheat(_ item: CheatItem) {
        guard let game = currentGame else { return }
        var next = readEnabledSet(in: game.cheatsURL)
        let turningOn = !next.contains(item.key)
        if turningOn && !item.isUsable {
            showToast("「\(item.name)」要改游戏代码，但没编进这个游戏包，开了也不生效", kind: .warning, duration: 4.0)
            return
        }

        var turnedOff: [String] = []
        if turningOn {
            next.insert(item.key)
            // Alternatives of the same cheat (x2 / x5 / x10 tiers, two patches on one hook) cannot be on together.
            for other in item.exclusiveWith where next.remove("\(item.file)/\(other)") != nil {
                turnedOff.append(other)
            }
        } else {
            next.remove(item.key)
        }

        if writeEnabledSet(next, in: game.cheatsURL) {
            enabledKeys = next.subtracting([Self.oneShotKey])
            if !turnedOff.isEmpty {
                showToast("已开启「\(item.name)」，并关闭同组的「\(turnedOff.joined(separator: "」「"))」", kind: .info)
            } else {
                showToast(turningOn ? "已开启常驻：\(item.name)" : "已关闭：\(item.name)", kind: .info)
            }
        } else {
            showToast("写入 enabled.txt 失败，请检查磁盘权限", kind: .warning)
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
        guard let game = currentGame else { return }
        let bid = game.buildID.isEmpty ? OoTRemakePresets.buildID : game.buildID
        let content = OoTRemakePresets.buildOneShotFileContent(
            bid: bid,
            entryName: Self.oneShotEntryName,
            offset: OoTRemakePresets.rupeeOffset,
            value: UInt32(clamping: rupeeTarget)
        )
        executeOneShotFile(in: game, content: content, label: "卢比 → \(rupeeTarget)")
    }

    func fireOoTAmmoOneShot(_ item: OoTQuickItem) {
        guard let game = currentGame else { return }
        let bid = game.buildID.isEmpty ? OoTRemakePresets.buildID : game.buildID
        let content = OoTRemakePresets.buildOneShotFileContent(
            bid: bid,
            entryName: Self.oneShotEntryName,
            offset: item.gdIntOffset,
            value: item.defaultAmount
        )
        executeOneShotFile(in: game, content: content, label: "\(item.title) → \(item.defaultAmount)")
    }

    func fireCheatItemPulse(_ item: CheatItem) {
        guard let game = currentGame, item.supportsOneShotPulse else { return }
        let bidHeader = game.buildID.isEmpty ? "[HUD OneShot]" : "[HUD OneShot BID=\(game.buildID)]"
        let body = ([bidHeader, "", "[\(Self.oneShotEntryName)]"] + item.lines).joined(separator: "\n") + "\n"
        executeOneShotFile(in: game, content: body, label: item.name)
    }

    private func executeOneShotFile(in game: GameEntry, content: String, label: String) {
        oneShotWorkItem?.cancel()
        isFiringOneShot = true

        let cheatsDir = game.cheatsURL
        let oneShotURL = cheatsDir.appendingPathComponent(Self.oneShotFileName)
        let statusURL = cheatsDir.appendingPathComponent("status.txt")
        let startTime = Date()
        let prevMtime = Self.fileMtime(statusURL)

        do {
            try FileManager.default.createDirectory(at: cheatsDir, withIntermediateDirectories: true)
            try Self.atomicWrite(content, to: oneShotURL)
            var enabled = readEnabledSet(in: cheatsDir)
            enabled.insert(Self.oneShotKey)
            guard writeEnabledSet(enabled, in: cheatsDir) else {
                isFiringOneShot = false
                showToast("无法写入 enabled.txt", kind: .warning)
                return
            }
        } catch {
            isFiringOneShot = false
            showToast("创建临时触发文件失败：\(error.localizedDescription)", kind: .warning)
            return
        }

        showToast("⚡ 正在单次注入：\(label)…", kind: .info, duration: 3.0)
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
        label: String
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
                        self.showToast("✅ 已写入 \(label)（单次触发完成，已自动断开）", kind: .success, duration: 3.5)
                    } else if st == "地址未就绪" {
                        self.showToast("⚠️ 存档数据未就绪，请进入游戏画面后再触发", kind: .warning, duration: 4.0)
                    } else {
                        self.showToast("⚠️ 触发返回状态：\(st)", kind: .warning, duration: 4.0)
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
                self.showToast("ℹ️ 未检测到游戏响应（请确认游戏正在运行且未卡在冻结态）", kind: .warning, duration: 4.0)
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
        var enabled = readEnabledSet(in: cheatsDir)
        if enabled.contains(Self.oneShotKey) {
            enabled.remove(Self.oneShotKey)
            _ = writeEnabledSet(enabled, in: cheatsDir)
        }
    }

    private func readEnabledSet(in cheatsDir: URL) -> Set<String> {
        let url = cheatsDir.appendingPathComponent("enabled.txt")
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return Set(text.split(whereSeparator: \.isNewline).map { String($0).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
    }

    private func writeEnabledSet(_ set: Set<String>, in cheatsDir: URL) -> Bool {
        let url = cheatsDir.appendingPathComponent("enabled.txt")
        let body = set.sorted().joined(separator: "\n") + (set.isEmpty ? "" : "\n")
        do {
            try Self.atomicWrite(body, to: url)
            return true
        } catch {
            return false
        }
    }

    private static func atomicWrite(_ text: String, to url: URL) throws {
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    private static func fileMtime(_ url: URL) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
    }

    private static func detectLastActive(gameFolder: URL, cheatsFolder: URL) -> Date {
        let candidates = [
            cheatsFolder.appendingPathComponent("status.txt"),
            gameFolder.appendingPathComponent("playtime.json"),
            gameFolder.appendingPathComponent("game.json")
        ]
        return candidates.compactMap { fileMtime($0) }.max() ?? .distantPast
    }

    private static func detectMainBuildID(gameFolder: URL, cheatsFolder: URL) -> String {
        // 1. Read NSO header +0x40 (8 bytes -> 16 uppercase hex chars), matching S2Arm pack/jobs/cheats.py
        let mainNSO = gameFolder.appendingPathComponent("image/mac/exefs/main")
        if let fh = try? FileHandle(forReadingFrom: mainNSO) {
            defer { try? fh.close() }
            if (try? fh.seek(toOffset: 0x40)) != nil,
               let bytes = try? fh.read(upToCount: 8), bytes.count == 8 {
                return bytes.map { String(format: "%02X", $0) }.joined()
            }
        }
        // 2. Fallback to 16-hex cheat filename in cheats/
        if let files = try? FileManager.default.contentsOfDirectory(atPath: cheatsFolder.path) {
            for f in files where f.lowercased().hasSuffix(".txt") {
                let stem = (f as NSString).deletingPathExtension.uppercased()
                if stem.count == 16, stem.allSatisfy(\.isHexDigit) {
                    return stem
                }
            }
        }
        return ""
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
    private static func readPackedKeys(gameFolder: URL) -> Set<String>? {
        let dir = gameFolder.appendingPathComponent("image/mac")
        guard let table = try? String(contentsOf: dir.appendingPathComponent("cpatch.tsv"), encoding: .utf8) else { return nil }
        func fileHash(_ id: Substring) -> String { id.split(separator: ":").prefix(2).joined(separator: ":") }
        var hooked: Set<String> = []
        for line in ((try? String(contentsOf: dir.appendingPathComponent("cpatch_rows.tsv"), encoding: .utf8)) ?? "").split(whereSeparator: \.isNewline)
        where line.hasPrefix("p\t") {
            if let id = line.range(of: "# cheat:").map({ line[$0.lowerBound...].dropFirst(2) }) { hooked.insert(fileHash(id)) }
        }
        var keys: Set<String> = []
        for line in table.split(whereSeparator: \.isNewline) {
            let cols = line.split(separator: "\t", omittingEmptySubsequences: false)
            if cols.count > 6, cols[0].hasPrefix("cheat:"), hooked.contains(fileHash(cols[0])) { keys.insert("\(cols[6])/\(cols[4])") }
        }
        return keys
    }

    private static func isHex8(_ w: String) -> Bool { w.count == 8 && w.allSatisfy(\.isHexDigit) }

    /// "0TMR00AA AAAAAAAA VVVVVVVV…" with M = 0: a plain store into the main module. Returns its offset and value.
    private static func mainStore(_ words: [String]) -> (addr: UInt64, value: String)? {
        guard words.count >= 3, let op = words.first.map(Array.init), op.count == 8, isHex8(words[0]), isHex8(words[1]),
              op[0] == "0", "1248".contains(op[1]), op[2] == "0", op[4] == "0", op[5] == "0",
              let addr = UInt64(String(op[6...7]) + words[1], radix: 16) else { return nil }
        return (addr, words[2...].joined())
    }

    static func parseAtmosphereCheats(fileName: String, text: String, codeEnd: UInt64?, packed: Set<String>?) -> [CheatItem] {
        struct Raw {
            var name: String
            var master: Bool
            var lines: [String] = []
            var folder: String? = nil
        }

        var raws: [Raw] = []
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("//") || line.hasPrefix("#") { continue }
            if (line.hasPrefix("[") && line.hasSuffix("]")) || (line.hasPrefix("{") && line.hasSuffix("}")) {
                let isMaster = line.hasPrefix("{")
                let inner = String(line.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
                raws.append(Raw(name: inner.isEmpty ? (isMaster ? "主代码" : "未命名") : inner, master: isMaster))
            } else {
                if raws.isEmpty { raws.append(Raw(name: "未命名", master: false)) }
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
            } else {
                entry.folder = folders.isEmpty ? nil : folders.joined(separator: " › ")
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
                lines: byName[name]!.lines,
                folder: byName[name]!.folder,
                isCodePatch: !mine.codeStores.isEmpty,
                needsKeypress: mine.keypress,
                isPacked: packed?.contains("\(fileName)/\(name)") ?? true,
                exclusiveWith: rivals
            )
        }
    }
}
