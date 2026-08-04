import XCTest
@testable import MonetKit

final class IAPRemoteConfigTests: XCTestCase {

    override func setUp() {
        super.setUp()
        MonetConfig.defaultProductIDs = ["com.example.app.week", "com.example.app.year"]
    }

    override func tearDown() {
        MonetConfig.defaultProductIDs = []
        super.tearDown()
    }

    func testDecodingFallsBackToDefaultProductIDsWhenAllProductMissing() throws {
        let json = Data(#"{"PaywallConfig": {}}"#.utf8)

        let config = try JSONDecoder().decode(IAPRemoteConfig.self, from: json)

        XCTAssertEqual(config.allProduct, MonetConfig.defaultProductIDs)
    }

    func testAllIDsMergesRemoteAndCompiledInWithoutDuplicates() throws {
        let json = Data(#"{"AllProduct": ["com.example.app.year", "com.example.app.month"]}"#.utf8)

        let config = try JSONDecoder().decode(IAPRemoteConfig.self, from: json)

        XCTAssertEqual(
            config.allIDs,
            ["com.example.app.week", "com.example.app.year", "com.example.app.month"]
        )
    }

    func testUnconfiguredPlacementIsOff() throws {
        let json = Data(#"""
        {"PaywallConfig": {"default": {"enable": true, "type": "dialog", "variant": 3},
                           "settings": {"enable": true}}}
        """#.utf8)

        let config = try JSONDecoder().decode(IAPRemoteConfig.self, from: json)

        // Không khai thì tắt — kể cả khi payload có entry "default" đang bật.
        XCTAssertFalse(config.config(for: "not_configured").enable)
        XCTAssertTrue(config.config(for: "settings").enable)
    }

    func testEveryPlacementIsOffWhenPayloadHasNoPaywallConfig() throws {
        let config = try JSONDecoder().decode(IAPRemoteConfig.self, from: Data("{}".utf8))

        XCTAssertFalse(config.config(for: "onboarding").enable)
        XCTAssertFalse(IAPRemoteConfig.fallback.config(for: "splash").enable)
    }

    func testPlacementLevelPascalCaseTipTextKeyOverridesGlobal() throws {
        let json = Data(#"""
        {"ShowTipTextPaywall": true, "PaywallConfig": {"onboarding": {"ShowTipTextPaywall": false}}}
        """#.utf8)

        let config = try JSONDecoder().decode(IAPRemoteConfig.self, from: json)

        XCTAssertFalse(config.config(for: "onboarding").showTipTextPaywall)
    }

    func testEncodedPlacementUsesPascalCaseTipTextKey() throws {
        // `jsonString` là default đăng ký với Firebase — phải trùng key với payload trên console.
        let config = IAPRemoteConfig(
            paywallConfig: ["onboarding": PaywallPlacementConfig(showTipTextPaywall: true)]
        )

        XCTAssertTrue(config.jsonString.contains("ShowTipTextPaywall"))
        XCTAssertFalse(config.jsonString.contains("show_tip_text_paywall"))
    }

    func testPlacementInheritsShowTipTextWhenNotSetPerPlacement() throws {
        let json = Data(#"""
        {"ShowTipTextPaywall": true, "PaywallConfig": {"onboarding": {"enable": true}}}
        """#.utf8)

        let config = try JSONDecoder().decode(IAPRemoteConfig.self, from: json)

        XCTAssertTrue(config.config(for: "onboarding").showTipTextPaywall)
    }
}
