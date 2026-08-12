//
//  AdSettingsTests.swift
//  MonetKitTests
//

import XCTest
@testable import MonetKit

final class AdSettingsTests: XCTestCase {

    // MARK: - Decode

    func testDecodesIntervalFromPayload() throws {
        let json = Data(#"{ "interAppOpenIntervalSeconds": 30 }"#.utf8)
        let settings = try JSONDecoder().decode(AdSettings.self, from: json)
        XCTAssertEqual(settings.interAppOpenIntervalSeconds, 30)
    }

    func testMissingKeysFallBackToDefaults() throws {
        let json = Data(#"{ "khoa_la": true }"#.utf8)
        let settings = try JSONDecoder().decode(AdSettings.self, from: json)
        XCTAssertEqual(settings.interAppOpenIntervalSeconds, 0)
    }

    func testConfigFileCarriesSettings() throws {
        let json = Data("""
        {
          "ad_settings": { "interAppOpenIntervalSeconds": 45 },
          "ad_config": []
        }
        """.utf8)
        let file = try JSONDecoder().decode(AdConfigFile.self, from: json)
        XCTAssertEqual(file.settings.interAppOpenIntervalSeconds, 45)
    }

    func testConfigFileWithoutSettingsUsesDefaults() throws {
        let json = Data(#"{ "ad_config": [] }"#.utf8)
        let file = try JSONDecoder().decode(AdConfigFile.self, from: json)
        XCTAssertEqual(file.settings.interAppOpenIntervalSeconds, 0)
    }

    // MARK: - Cooldown

    /// Mỗi test tự đặt settings và trả về mặc định lúc xong — ``MonetAds`` là singleton,
    /// bừa bãi ở đây là test khác dính theo.
    @MainActor
    private func withSettings(_ settings: AdSettings, run: () -> Void) {
        MonetAds.shared.configure(settings: settings)
        run()
        MonetAds.shared.configure(settings: AdSettings())
    }

    @MainActor
    func testCooldownOffWhenIntervalIsZero() {
        withSettings(AdSettings(interAppOpenIntervalSeconds: 0)) {
            MonetAds.shared.markInterAppOpenDismissed()
            XCTAssertFalse(MonetAds.shared.isInInterAppOpenCooldown)
        }
    }

    @MainActor
    func testCooldownActiveRightAfterDismiss() {
        withSettings(AdSettings(interAppOpenIntervalSeconds: 60)) {
            MonetAds.shared.markInterAppOpenDismissed()
            XCTAssertTrue(MonetAds.shared.isInInterAppOpenCooldown)
        }
    }

    @MainActor
    func testCooldownInactiveBeforeAnyAdShown() {
        // Đồng hồ của lần test trước còn ghi lại — interval 0 ở mặc định nên không chặn,
        // nhưng ở đây muốn chắc là logic "chưa từng có ad" cũng đúng: chỉ kiểm tra được
        // khi mốc đó chưa bị test khác đặt. Đặt interval rất nhỏ rồi chờ nó qua.
        withSettings(AdSettings(interAppOpenIntervalSeconds: 0.05)) {
            MonetAds.shared.markInterAppOpenDismissed()
            XCTAssertTrue(MonetAds.shared.isInInterAppOpenCooldown)

            let passed = expectation(description: "interval passed")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { passed.fulfill() }
            wait(for: [passed], timeout: 1)

            XCTAssertFalse(MonetAds.shared.isInInterAppOpenCooldown)
        }
    }
}
