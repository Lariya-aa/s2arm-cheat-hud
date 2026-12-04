import Darwin
import Foundation
import XCTest
@testable import S2ArmCheatHUD

final class CheatStoreTests: XCTestCase {
    private var library: URL!
    private var game: URL!
    private var cheats: URL!

    override func setUpWithError() throws {
        library = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        game = library.appendingPathComponent("games/Test game")
        cheats = game.appendingPathComponent("cheats")
        try FileManager.default.createDirectory(at: cheats, withIntermediateDirectories: true)
        try #"{"id":"0000000000000001","ios":{"mainBid":"a1b2c3d4e5f60718CCDDEE00"}}"#
            .write(to: game.appendingPathComponent("game.json"), atomically: true, encoding: .utf8)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: library)
    }

    func testFiltersPublicLibrariesAndRetainsIncompatibleImports() throws {
        try write("[Match BiD = a1b2c3d4e5f60718aaBB]\n[One]\n640F0000 00000000 00000001\n", "match.txt")
        try write("[One]\n640F0000 00000000 00000001\n", "0000000000000000.library.txt")
        try write("[One]\n640F0000 00000000 00000001\n", "0000000000000000.player.txt")
        try write("[Old BID=0000000000000000]\n[One]\n640F0000 00000000 00000001\n", "untracked.txt")
        try write("[One]\n640F0000 00000000 00000001\n", "no-build.txt")
        try write("[Old BID=0000000000000000]\n[One]\n640F0000 00000000 00000001\n", "library-s2arm.txt")
        try write(#"{"match.txt":{"from":"library"},"0000000000000000.library.txt":{"from":"library"},"0000000000000000.player.txt":{"from":"player"},"library.txt":{"from":"library"}}"#, "sources.json")

        let store = makeStore()
        XCTAssertEqual(store.cheatSections.map(\.file), ["0000000000000000.player.txt", "match.txt", "no-build.txt", "untracked.txt"])
        let imported = try XCTUnwrap(store.cheatItems.first { $0.file == "0000000000000000.player.txt" })
        let untracked = try XCTUnwrap(store.cheatItems.first { $0.file == "untracked.txt" })
        let matching = try XCTUnwrap(store.cheatItems.first { $0.file == "match.txt" })
        let noBuild = try XCTUnwrap(store.cheatItems.first { $0.file == "no-build.txt" })
        XCTAssertFalse(imported.isUsable)
        XCTAssertFalse(untracked.supportsOneShotPulse)
        XCTAssertEqual(store.displayStatus(for: imported), "版本不符")
        XCTAssertEqual(store.displayStatus(for: untracked), "版本不符")
        XCTAssertTrue(matching.isUsable)
        XCTAssertTrue(noBuild.isUsable)

        store.toggleCheat(imported)
        store.fireCheatItemPulse(untracked)
        XCTAssertFalse(FileManager.default.fileExists(atPath: cheats.appendingPathComponent("enabled.txt").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: cheats.appendingPathComponent(CheatStore.oneShotFileName).path))

        try write("\(imported.key)\n", "enabled.txt")
        store.refreshStatusOnly()
        store.toggleCheat(imported)
        XCTAssertEqual(try read("enabled.txt"), "")
    }

    func testUnknownGameBuildIsNotInferredFromCheatFilename() throws {
        try #"{"id":"0000000000000001"}"#
            .write(to: game.appendingPathComponent("game.json"), atomically: true, encoding: .utf8)
        try write("[One]\n640F0000 00000000 00000001\n", "0000000000000000.txt")
        try write("[One]\n640F0000 00000000 00000001\n", "A1B2C3D4E5F60718.library.txt")
        try write(#"{"A1B2C3D4E5F60718.library.txt":{"from":"library"}}"#, "sources.json")

        let store = makeStore()
        XCTAssertEqual(store.currentGame?.buildID, "")
        XCTAssertEqual(store.cheatItems.count, 2)
        XCTAssertTrue(store.cheatItems.allSatisfy(\.isUsable))
    }

    func testSyncsExternalSwitchesBeforeEngineWritesStatus() throws {
        try write("[One]\n640F0000 00000000 00000001\n", "fixture.txt")
        let store = makeStore()
        let item = try XCTUnwrap(store.cheatItems.first)
        try write("\(item.key)\n", "enabled.txt")
        store.refreshStatusOnly()
        XCTAssertTrue(store.isEnabled(item))
        XCTAssertEqual(store.displayStatus(for: item), "等待生效…")

        try write("\(item.key)\t关\n", "status.txt")
        store.refreshStatusOnly()
        XCTAssertEqual(store.displayStatus(for: item), "等待生效…")

        try write("\(item.key)\t生效中\n", "status.txt")
        store.refreshStatusOnly()
        XCTAssertEqual(store.displayStatus(for: item), "生效中")

        try write("", "enabled.txt")
        store.refreshStatusOnly()
        XCTAssertFalse(store.isEnabled(item))
        XCTAssertEqual(store.displayStatus(for: item), "等待生效…")

        try write("\(item.key)\t关\n", "status.txt")
        store.refreshStatusOnly()
        XCTAssertEqual(store.displayStatus(for: item), "关")
    }

    func testToggleUsesSharedLockAndPreservesExternalKeys() throws {
        try write("[One]\n640F0000 00000000 00000001\n", "fixture.txt")
        let store = makeStore()
        let item = try XCTUnwrap(store.cheatItems.first)
        let lock = open(cheats.appendingPathComponent(".enabled.lock").path, O_CREAT | O_WRONLY, 0o600)
        guard lock >= 0 else { return XCTFail("Could not open fixture lock") }
        defer { close(lock) }
        XCTAssertEqual(flock(lock, LOCK_EX | LOCK_NB), 0)
        try write("external.txt/Other\n", "enabled.txt")
        store.toggleCheat(item)
        XCTAssertEqual(try read("enabled.txt"), "external.txt/Other\n")
        XCTAssertEqual(flock(lock, LOCK_UN), 0)

        store.toggleCheat(item)
        XCTAssertEqual(try read("enabled.txt"), "external.txt/Other\n\(item.key)\n")
    }

    func testReloadUsesInstalledBuildAndRejectsStaleActions() throws {
        let file = "a1b2c3d4e5f60718.player.txt"
        try write("[One]\n640F0000 00000000 00000001\n", file)
        let store = makeStore()
        let stale = try XCTUnwrap(store.cheatItems.first)
        XCTAssertTrue(stale.isUsable)

        let exefs = game.appendingPathComponent("image/mac/exefs")
        try FileManager.default.createDirectory(at: exefs, withIntermediateDirectories: true)
        var nso = Data("NSO0".utf8)
        nso.append(Data(repeating: 0, count: 0x40 - nso.count))
        nso.append(Data(repeating: 0x12, count: 8))
        try nso.write(to: exefs.appendingPathComponent("main"))
        store.reloadCurrentGameCheats()
        XCTAssertEqual(store.currentGame?.buildID, "1212121212121212")
        XCTAssertEqual(store.cheatItems.map { store.displayStatus(for: $0) }, ["版本不符"])

        store.toggleCheat(stale)
        store.fireCheatItemPulse(stale)
        XCTAssertFalse(FileManager.default.fileExists(atPath: cheats.appendingPathComponent("enabled.txt").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: cheats.appendingPathComponent(CheatStore.oneShotFileName).path))
    }

    func testOneShotAndCleanupPreserveOtherWritersKeys() throws {
        try write("[One]\n640F0000 00000000 00000001\n", "fixture.txt")
        try write("external.txt/Other\n", "enabled.txt")
        let store = makeStore()
        let item = try XCTUnwrap(store.cheatItems.first)
        let lock = open(cheats.appendingPathComponent(".enabled.lock").path, O_CREAT | O_WRONLY, 0o600)
        guard lock >= 0 else { return XCTFail("Could not open fixture lock") }
        defer { close(lock) }
        XCTAssertEqual(flock(lock, LOCK_EX | LOCK_NB), 0)

        store.fireCheatItemPulse(item)
        XCTAssertFalse(store.isFiringOneShot)
        XCTAssertFalse(FileManager.default.fileExists(atPath: cheats.appendingPathComponent(CheatStore.oneShotFileName).path))
        XCTAssertEqual(try read("enabled.txt"), "external.txt/Other\n")
        XCTAssertEqual(flock(lock, LOCK_UN), 0)

        store.fireCheatItemPulse(item)
        XCTAssertTrue(store.isFiringOneShot)
        XCTAssertEqual(try read("enabled.txt"), "\(CheatStore.oneShotKey)\nexternal.txt/Other\n")
        _ = try read(CheatStore.oneShotFileName)

        store.cleanupAllOneShots()
        XCTAssertFalse(store.isFiringOneShot)
        XCTAssertFalse(FileManager.default.fileExists(atPath: cheats.appendingPathComponent(CheatStore.oneShotFileName).path))
        XCTAssertEqual(try read("enabled.txt"), "external.txt/Other\n")
    }

    func testUnreadableEnabledFileIsPreserved() throws {
        try write("[One]\n640F0000 00000000 00000001\n", "fixture.txt")
        let enabled = cheats.appendingPathComponent("enabled.txt")
        let badUTF8 = Data([0xff])
        try badUTF8.write(to: enabled)

        let store = makeStore()
        store.toggleCheat(try XCTUnwrap(store.cheatItems.first))
        XCTAssertEqual(try Data(contentsOf: enabled), badUTF8)
    }

    private func makeStore() -> CheatStore {
        let name = "S2ARM_LIBRARY"
        let previous = getenv(name).map { String(cString: $0) }
        setenv(name, library.path, 1)
        defer {
            if let previous { setenv(name, previous, 1) } else { unsetenv(name) }
        }
        return CheatStore()
    }

    private func write(_ text: String, _ file: String) throws {
        try text.write(to: cheats.appendingPathComponent(file), atomically: true, encoding: .utf8)
    }

    private func read(_ file: String) throws -> String {
        try String(contentsOf: cheats.appendingPathComponent(file), encoding: .utf8)
    }
}
