import XCTest
@testable import S2ArmCheatHUD

final class HUDLocalizationTests: XCTestCase {
    func testSystemLanguageMatchesRegionalPreferences() {
        XCTAssertEqual(HUDLanguage.preferred(for: ["en-GB", "ja-JP"]), .english)
        XCTAssertEqual(HUDLanguage.preferred(for: ["fr-FR", "ja-JP"]), .japanese)
        XCTAssertEqual(HUDLanguage.preferred(for: ["zh-CN", "en-US"]), .simplifiedChinese)
        XCTAssertEqual(HUDLanguage.preferred(for: ["fr-FR"]), .simplifiedChinese)
    }

    func testLocalizedStatusAndFormattedText() {
        let chinese = HUDLocalization(language: .simplifiedChinese)
        let english = HUDLocalization(language: .english)
        let japanese = HUDLocalization(language: .japanese)
        XCTAssertEqual(chinese("menu.language"), "语言")
        XCTAssertEqual(english("menu.language"), "Language")
        XCTAssertEqual(japanese("menu.language"), "言語")
        XCTAssertEqual(chinese.status("生效中"), "生效中")
        XCTAssertEqual(english.status("生效中"), "Active")
        XCTAssertEqual(japanese.status("生效中（编进游戏）"), "有効（組み込み済み）")
        XCTAssertEqual(japanese.status("Unknown status"), "Unknown status")
        XCTAssertEqual(english("cheat.usableCount", 2, 10), "2 / 10 usable")
        XCTAssertEqual(japanese("oot.ammo.result", japanese("oot.ammo.sticks"), 30), "デクの棒 → 30")
    }

    func testUnnamedCheatIsLocalizedWithoutChangingItsKey() throws {
        let english = HUDLocalization(language: .english)
        let unnamed = try XCTUnwrap(CheatStore.parseAtmosphereCheats(
            fileName: "fixture.txt", text: "[]\n640F0000 00000000 00000001", codeEnd: nil, packed: nil
        ).first)
        let named = try XCTUnwrap(CheatStore.parseAtmosphereCheats(
            fileName: "fixture.txt", text: "[未命名]\n640F0000 00000000 00000001", codeEnd: nil, packed: nil
        ).first)
        XCTAssertEqual(unnamed.key, "fixture.txt/未命名")
        XCTAssertEqual(unnamed.displayName(using: english), "Unnamed Cheat")
        XCTAssertEqual(named.displayName(using: english), "未命名")
    }
}
