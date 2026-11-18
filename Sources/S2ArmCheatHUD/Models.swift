import Foundation

struct GameEntry: Identifiable, Hashable {
    let id: String          // Title ID (e.g. 0400486024DEC000)
    let name: String        // Folder / display name
    let folderURL: URL
    let cheatsURL: URL
    let buildID: String     // 16-char uppercase main BID if detected
    let lastActive: Date

    var isOcarinaOfTimeRemake: Bool {
        id.uppercased() == "0400486024DEC000" || buildID.uppercased().hasPrefix("E0F3CCFAF50065AE")
    }
}

struct CheatItem: Identifiable, Hashable {
    let file: String
    let name: String
    let lines: [String]
    let isCodePatch: Bool
    let conflictsWith: String?

    var key: String { "\(file)/\(name)" }
    var id: String { key }

    /// Whether this cheat writes only to RAM / dynamic pointers (safe for 1-shot pulse execution)
    var supportsOneShotPulse: Bool { !isCodePatch }
}

struct OoTQuickItem: Identifiable, Hashable {
    let id: String
    let title: String
    let subtitle: String
    let icon: String
    let gdIntOffset: UInt32
    let defaultAmount: UInt32
}

enum OoTRemakePresets {
    static let buildID = "E0F3CCFAF50065AE"
    static let rupeeOffset: UInt32 = 0x00000134
    static let rupeeWalletTiers: [(label: String, value: Int)] = [
        ("99 · 初始钱包", 99),
        ("200 · 成年钱包", 200),
        ("500 · 巨人钱包", 500),
        ("9999 · 突破上限", 9999)
    ]

    static let ammoItems: [OoTQuickItem] = [
        OoTQuickItem(id: "sticks", title: "德库木棍", subtitle: "补满 30", icon: "wand.and.rays", gdIntOffset: 0x00000A6C, defaultAmount: 30),
        OoTQuickItem(id: "nuts", title: "德库坚果", subtitle: "补满 40", icon: "sparkles", gdIntOffset: 0x00000A1C, defaultAmount: 40),
        OoTQuickItem(id: "seeds", title: "弹弓种子", subtitle: "补满 50", icon: "scope", gdIntOffset: 0x00000A44, defaultAmount: 50),
        OoTQuickItem(id: "bombs", title: "炸弹袋", subtitle: "补满 40", icon: "flame.fill", gdIntOffset: 0x0000083C, defaultAmount: 40),
        OoTQuickItem(id: "arrows", title: "弓箭袋", subtitle: "补满 50", icon: "location.north.line.fill", gdIntOffset: 0x00000814, defaultAmount: 50),
        OoTQuickItem(id: "bombchus", title: "炸弹鼠", subtitle: "补满 50", icon: "bolt.horizontal.circle.fill", gdIntOffset: 0x000008DC, defaultAmount: 50),
        OoTQuickItem(id: "beans", title: "魔法豆", subtitle: "补满 10", icon: "leaf.fill", gdIntOffset: 0x00000C24, defaultAmount: 10)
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
