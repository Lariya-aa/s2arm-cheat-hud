import Foundation

enum HUDLanguage: String, CaseIterable {
    case simplifiedChinese = "zh-Hans"
    case english = "en"
    case japanese = "ja"

    var menuTitle: String {
        switch self {
        case .simplifiedChinese: return "简体中文"
        case .english: return "English"
        case .japanese: return "日本語"
        }
    }

    static func preferred(for preferences: [String]) -> Self {
        for preference in preferences {
            switch Locale.Language(identifier: preference).languageCode?.identifier {
            case "zh": return .simplifiedChinese
            case "en": return .english
            case "ja": return .japanese
            default: continue
            }
        }
        return .simplifiedChinese
    }
}

struct HUDLocalization {
    let language: HUDLanguage
    private let bundle: Bundle

    init(language: HUDLanguage) {
        self.language = language
        #if SWIFT_PACKAGE
        let resources = Bundle.module
        #else
        let resources = Bundle.main
        #endif
        // SwiftPM can lowercase the folder name (zh-hans.lproj).
        let folder = resources.localizations.first {
            $0.caseInsensitiveCompare(language.rawValue) == .orderedSame
        } ?? language.rawValue
        bundle = resources.url(forResource: folder, withExtension: "lproj")
            .flatMap(Bundle.init(url:)) ?? resources
    }

    func callAsFunction(_ key: String, _ arguments: CVarArg...) -> String {
        let text = bundle.localizedString(forKey: key, value: nil, table: nil)
        return arguments.isEmpty ? text : String(format: text, arguments: arguments)
    }

    // status.txt uses these values as part of S2Arm's file protocol.
    func status(_ raw: String) -> String {
        switch raw {
        case "关": return self("status.off")
        case "等待生效…": return self("status.pending")
        case "生效中": return self("status.active")
        case "生效中（编进游戏）": return self("status.activePacked")
        case "地址未就绪": return self("status.addressNotReady")
        case "游戏未装载": return self("status.gameNotLoaded")
        case "改代码，不支持": return self("status.unsupportedCode")
        case "改代码，没编进包": return self("status.unpackedCode")
        case "版本不符": return self("status.buildMismatch")
        case "指令有误": return self("status.invalidCode")
        case "执行出错": return self("status.executionError")
        default: return raw
        }
    }
}
