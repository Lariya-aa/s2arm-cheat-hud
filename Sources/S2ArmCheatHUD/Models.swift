import Foundation
import CryptoKit

struct GameEntry: Identifiable, Hashable {
    let id: String          // Title ID (e.g. 0400486024DEC000)
    let name: String        // Folder / display name
    let folderURL: URL
    let cheatsURL: URL
    let lastActive: Date
    var buildID = ""        // 16-char uppercase main BID if detected
    /// Main NSO `.rodata` start. Stores below it patch code, which S2Arm can only apply when it builds the package.
    var codeEnd: UInt64?
    /// The cheat entries S2Arm compiled into this package (image/mac/cpatch.tsv); nil = unknown.
    var packedIndex: PackedIndex?

    var isOcarinaOfTimeRemake: Bool {
        buildID == OoTRemakePresets.buildID || (buildID.isEmpty && id == "0400486024DEC000")
    }
}

/// What S2Arm compiled into a game package.
struct PackedIndex: Hashable {
    /// "file/name" of the entries the packer compiled under their plain name.
    var names: Set<String> = []
    /// "file/name" -> the hash of the text of the entries the packer compiled as "@hold:<32 hex digits>:<name>".
    var holdHashes: [String: Set<String>] = [:]

    /// Is this cheat entry in the package? A held-button entry is compiled under "@hold:<sha256>:<name>", so it only
    /// counts when that hash still matches the source text: a hash that no longer matches means the package was built
    /// from an older text of this cheat, which is not the same thing as "never compiled".
    func contains(key: String, sourceHashes: Set<String>) -> Bool {
        if names.contains(key) { return true }
        guard let hashes = holdHashes[key] else { return false }
        return !hashes.isDisjoint(with: sourceHashes)
    }

    /// "@hold:<32 hex digits>:<entry name>" -> the hash the packer compiled it from, and the entry name itself.
    /// The hex digits are compared in lower case.
    static func holdEntry(_ compiled: String) -> (hash: String, name: String)? {
        let prefix = "@hold:"
        guard compiled.hasPrefix(prefix) else { return nil }
        let rest = compiled.dropFirst(prefix.count)
        let hash = rest.prefix(32)
        guard hash.count == 32, hash.allSatisfy({ $0.isASCII && $0.isHexDigit }) else { return nil }
        guard rest.dropFirst(32).hasPrefix(":") else { return nil }
        return (hash.lowercased(), String(rest.dropFirst(33)))
    }

    /// SHA-256 of the canonical form of an entry: one instruction per line, every word upper case, a single space
    /// inside a line, LF between the lines and no trailing LF.
    static func sha256Hex(_ lines: [String]) -> String {
        SHA256.hash(data: Data(lines.joined(separator: "\n").utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// The first 32 hex digits of that SHA-256: what the packer puts into an "@hold:<32 hex>:<name>" entry name.
    static func sourceHash(_ lines: [String]) -> String {
        String(sha256Hex(lines).prefix(32))
    }
}

struct CheatItem: Identifiable, Hashable {
    let file: String
    let name: String
    let hasExplicitName: Bool
    let lines: [String]
    let folder: String?           // Breeze-style folder path the entry sits in
    let isCodePatch: Bool         // writes game code: only works when compiled into the package
    let needsKeypress: Bool       // has a keypress conditional: cannot be pulsed from the panel
    let isPacked: Bool            // S2Arm compiled it into the package (true when unknown)
    let isBuildMismatch: Bool
    let exclusiveWith: [String]   // other entries of the same file that are alternatives to this one

    var key: String { "\(file)/\(name)" }
    var id: String { key }

    func displayName(using localization: HUDLocalization) -> String {
        hasExplicitName ? name : localization("cheat.unnamed")
    }

    /// Runtime-only entries (pointer / data writes) can be fired once and disconnected.
    var supportsOneShotPulse: Bool { !isBuildMismatch && !isCodePatch && !needsKeypress }
    var isUsable: Bool { !isBuildMismatch && (!isCodePatch || isPacked) }
}

struct OoTQuickItem: Identifiable, Hashable {
    let id: String
    let titleKey: String
    let icon: String
    let gdIntOffset: UInt32
    let defaultAmount: UInt32
}

enum OoTRemakePresets {
    static let buildID = "E0F3CCFAF50065AE"
    // GD_INT record offsets: index in romfs GameData/GameDataList.Product.110.byml `Int` list × 0x28 + 0x1C
    // (record = 0x28 bytes, live value at +0x1C, shadow copy at +0x20).
    // Rupees = PlayerStatus.CurrentRupee (Int[962]); ammo = <actor>.StockNum, e.g. Item_DekuStick (Int[1021]).
    static let rupeeOffset: UInt32 = 0x0000966C
    static let rupeeWalletTiers: [(labelKey: String, value: Int)] = [
        ("oot.wallet.default", 99),
        ("oot.wallet.adult", 200),
        ("oot.wallet.giant", 500),
        ("oot.wallet.overLimit", 9999)
    ]

    static let ammoItems: [OoTQuickItem] = [
        OoTQuickItem(id: "sticks", titleKey: "oot.ammo.sticks", icon: "wand.and.rays", gdIntOffset: 0x00009FA4, defaultAmount: 30),       // Item_DekuStick
        OoTQuickItem(id: "nuts", titleKey: "oot.ammo.nuts", icon: "sparkles", gdIntOffset: 0x00009F54, defaultAmount: 40),              // Item_DekuNut
        OoTQuickItem(id: "seeds", titleKey: "oot.ammo.seeds", icon: "scope", gdIntOffset: 0x00009F7C, defaultAmount: 50),                // Item_DekuSeed
        OoTQuickItem(id: "bombs", titleKey: "oot.ammo.bombs", icon: "flame.fill", gdIntOffset: 0x00009D74, defaultAmount: 40),             // Item_Bomb
        OoTQuickItem(id: "arrows", titleKey: "oot.ammo.arrows", icon: "location.north.line.fill", gdIntOffset: 0x00009D4C, defaultAmount: 50), // Item_Arrow_Normal
        OoTQuickItem(id: "bombchus", titleKey: "oot.ammo.bombchus", icon: "bolt.horizontal.circle.fill", gdIntOffset: 0x00009E14, defaultAmount: 50), // Item_Bombchu
        OoTQuickItem(id: "beans", titleKey: "oot.ammo.beans", icon: "leaf.fill", gdIntOffset: 0x0000A15C, defaultAmount: 10)               // Item_MagicBean
    ]

    /// Generates an Atmosphere dynamic pointer cheat targeting GameDataMgr -> GD_INT objects[i] (writing both v[0] and shadow copy v[1]).
    /// Intentionally omits C0 null-guards so S2Arm's Cheats.cs accurately reports "地址未就绪" if no save is loaded yet,
    /// and "生效中" only when both v[0] (+0x1C) and v[1] (+0x20) were genuinely written to guest memory.
    static func buildOneShotFileContent(bid: String, entryName: String, offset: UInt32, value: UInt32) -> String {
        let offHex = String(format: "%08X", offset)
        let valHex = String(format: "%08X", value)
        return """
        [HUD OneShot BID=\(bid)]

        [\(entryName)]
        580F0000 04E842A8
        580F1000 000000D8
        780F0000 \(offHex)
        640F1000 00000000 \(valHex)
        640F0000 00000000 \(valHex)
        """ + "\n"
    }
}
