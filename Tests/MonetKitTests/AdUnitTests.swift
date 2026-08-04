//
//  AdUnitTests.swift
//  MonetKitTests
//

import XCTest
@testable import MonetKit

final class AdUnitTests: XCTestCase {

    /// Payload viết tay trên Firebase console phải decode được y nguyên.
    /// Đây là chỗ `AdPlacement` cũ hỏng: `adUnitIDs: [AdNetwork: String]` bị Swift
    /// encode thành mảng phẳng, nên mọi JSON dạng object đều decode thất bại.
    func testDecodesHandWrittenRemoteConfigPayload() throws {
        let json = """
        [
          { "placement": "splash_open", "format": "appOpen",      "adUnitID": "ca-app-pub-1/open" },
          { "placement": "home_inter",  "format": "interstitial", "adUnitID": "ca-app-pub-1/inter" },
          { "placement": "home_banner", "format": "banner",       "adUnitID": "ca-app-pub-1/banner", "enable": false }
        ]
        """

        let units = try JSONDecoder().decode([AdUnit].self, from: Data(json.utf8))

        XCTAssertEqual(units.count, 3)
        XCTAssertEqual(units[0].format, .appOpen)
        XCTAssertEqual(units[1].adUnitID, "ca-app-pub-1/inter")
        XCTAssertEqual(units[1].placement, "home_inter")
    }

    /// Thiếu `enable` thì mặc định bật — quên khai flag không được âm thầm tắt quảng cáo.
    func testMissingEnableDefaultsToOn() throws {
        let json = #"{ "placement": "p", "format": "native", "adUnitID": "ca-app-pub-1/native" }"#
        let unit = try JSONDecoder().decode(AdUnit.self, from: Data(json.utf8))

        XCTAssertTrue(unit.enable)
        XCTAssertTrue(unit.isUsable)
    }

    /// Encode rồi decode lại phải ra đúng giá trị cũ — nhờ vậy `jsonString(for:)`
    /// dùng làm Remote Config default mới có nghĩa.
    func testRoundTripsThroughJSON() throws {
        let units = [
            AdUnit(placement: "a", format: .rewarded, adUnitID: "ca-app-pub-1/rewarded"),
            AdUnit(placement: "b", format: .banner, adUnitID: "ca-app-pub-1/banner", enable: false)
        ]

        let json = AdRemoteConfig.jsonString(for: units)
        let decoded = try JSONDecoder().decode([AdUnit].self, from: Data(json.utf8))

        XCTAssertEqual(decoded, units)
    }

    /// Ad unit id rỗng thì coi như không dùng được, dù `enable` là true.
    func testBlankAdUnitIDIsNotUsable() {
        let unit = AdUnit(placement: "p", format: .interstitial, adUnitID: "   ")
        XCTAssertFalse(unit.isUsable)
    }

    /// Format sai thì không phát ra manager — placement khai nhầm loại không được
    /// âm thầm chạy sang loại khác.
    @MainActor
    func testManagerLookupRespectsFormatAndEnableFlag() {
        let ads = MonetAds.shared
        ads.configure(units: [
            AdUnit(placement: "t_inter", format: .interstitial, adUnitID: "ca-app-pub-1/inter"),
            AdUnit(placement: "t_off", format: .interstitial, adUnitID: "ca-app-pub-1/off", enable: false)
        ])

        XCTAssertNotNil(ads.interstitial("t_inter"))
        XCTAssertNil(ads.rewarded("t_inter"), "khai interstitial mà xin rewarded thì phải nil")
        XCTAssertNil(ads.interstitial("t_off"), "vị trí đang tắt thì không phát manager")
        XCTAssertNil(ads.interstitial("t_chua_khai"), "vị trí chưa cấu hình thì không phát manager")
    }

    /// Gọi hai lần cùng placement phải ra đúng một manager, để ad đã load không bị bỏ phí.
    @MainActor
    func testManagerIsCachedPerPlacement() {
        let ads = MonetAds.shared
        ads.configure(units: [
            AdUnit(placement: "t_cache", format: .appOpen, adUnitID: "ca-app-pub-1/open")
        ])

        let first = ads.appOpen("t_cache")
        let second = ads.appOpen("t_cache")

        XCTAssertNotNil(first)
        XCTAssertTrue(first === second)
    }
}
