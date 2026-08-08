//
//  AdUnitTests.swift
//  MonetAdsTests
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
        XCTAssertEqual(units[1].adUnitIDs, ["ca-app-pub-1/inter"])
        XCTAssertEqual(units[1].placement, "home_inter")
    }

    /// Payload cũ chỉ có `adUnitID` (một chuỗi) vẫn phải chạy sau khi kit chuyển sang
    /// thác nước — nếu không thì mọi app đang chạy sẽ mất sạch quảng cáo lúc cập nhật kit.
    func testDecodesLegacySingleIDIntoWaterfall() throws {
        let json = #"{ "placement": "p", "format": "interstitial", "adUnitID": "ca-app-pub-1/x" }"#
        let unit = try JSONDecoder().decode(AdUnit.self, from: Data(json.utf8))

        XCTAssertEqual(unit.adUnitIDs, ["ca-app-pub-1/x"])
        XCTAssertTrue(unit.isUsable)
    }

    /// Dạng mảng giữ nguyên thứ tự khai — thứ tự chính là thứ tự thử của thác nước.
    func testDecodesWaterfallListInOrder() throws {
        let json = """
        {
          "placement": "p",
          "format": "rewarded",
          "adUnitIDs": ["ca-app-pub-1/cao", "ca-app-pub-1/giua", "ca-app-pub-1/thap"],
          "timeoutSeconds": 6,
          "refreshSeconds": 45
        }
        """
        let unit = try JSONDecoder().decode(AdUnit.self, from: Data(json.utf8))

        XCTAssertEqual(unit.adUnitIDs, ["ca-app-pub-1/cao", "ca-app-pub-1/giua", "ca-app-pub-1/thap"])
        XCTAssertEqual(unit.resolvedTimeout, 6)
        XCTAssertEqual(unit.resolvedRefresh, 45)
    }

    /// Không có id nào thì entry vô nghĩa, phải ném chứ không âm thầm tạo vị trí rỗng.
    func testDecodingThrowsWhenNoAdUnitIDAtAll() {
        let json = #"{ "placement": "p", "format": "native" }"#
        XCTAssertThrowsError(try JSONDecoder().decode(AdUnit.self, from: Data(json.utf8)))
    }

    /// Thiếu `nativeStyle` thì rơi về dáng thấp nhất.
    func testMissingNativeStyleFallsBackToShortest() throws {
        let json = #"{ "placement": "p", "format": "native", "adUnitID": "id" }"#
        let unit = try JSONDecoder().decode(AdUnit.self, from: Data(json.utf8))

        XCTAssertNil(unit.nativeStyle)
        XCTAssertEqual(unit.resolvedNativeStyle, .size190)
    }

    /// Payload trên console viết kiểu nào cũng phải ra đúng dáng, và bí danh `style`
    /// vẫn đọc được.
    func testNativeStyleAcceptsAliasesAndLooseSpelling() throws {
        let snake = #"{ "placement": "p", "format": "native", "adUnitID": "id", "nativeStyle": "full_screen" }"#
        XCTAssertEqual(try JSONDecoder().decode(AdUnit.self, from: Data(snake.utf8)).resolvedNativeStyle, .fullScreen)

        let alias = #"{ "placement": "p", "format": "native", "adUnitID": "id", "style": "320X250" }"#
        XCTAssertEqual(try JSONDecoder().decode(AdUnit.self, from: Data(alias.utf8)).resolvedNativeStyle, .size250)

        // Chỉ gõ chiều cao cũng nhận, vì bề rộng luôn là 320.
        let bare = #"{ "placement": "p", "format": "native", "adUnitID": "id", "nativeStyle": "190" }"#
        XCTAssertEqual(try JSONDecoder().decode(AdUnit.self, from: Data(bare.utf8)).resolvedNativeStyle, .size190)
    }

    /// Gõ sai dáng thì rơi về dáng thấp nhất chứ không ném — một entry hỏng không được
    /// làm hỏng cả danh mục.
    func testUnknownNativeStyleFallsBackInsteadOfThrowing() throws {
        let json = #"{ "placement": "p", "format": "native", "adUnitID": "id", "nativeStyle": "huge" }"#
        let unit = try JSONDecoder().decode(AdUnit.self, from: Data(json.utf8))

        XCTAssertEqual(unit.resolvedNativeStyle, .size190)
    }

    /// Thiếu `enable` thì mặc định bật — quên khai flag không được âm thầm tắt quảng cáo.
    func testMissingEnableDefaultsToOn() throws {
        let json = #"{ "placement": "p", "format": "native", "adUnitID": "ca-app-pub-1/native" }"#
        let unit = try JSONDecoder().decode(AdUnit.self, from: Data(json.utf8))

        XCTAssertTrue(unit.enable)
        XCTAssertTrue(unit.isUsable)
    }

    /// Thiếu timeout thì dùng mặc định của kit; thiếu refresh thì coi như không tự nạp lại.
    /// Số `<= 0` cũng phải bị quy về hai mặc định đó, không được thành "chờ 0 giây".
    func testTimeoutAndRefreshFallBackToDefaults() throws {
        let json = #"{ "placement": "p", "format": "banner", "adUnitID": "id", "timeoutSeconds": 0 }"#
        let unit = try JSONDecoder().decode(AdUnit.self, from: Data(json.utf8))

        XCTAssertEqual(unit.resolvedTimeout, AdUnit.defaultTimeoutSeconds)
        XCTAssertNil(unit.resolvedRefresh)
    }

    /// Encode rồi decode lại phải ra đúng giá trị cũ — nhờ vậy `jsonString(for:)`
    /// dùng làm Remote Config default mới có nghĩa.
    func testRoundTripsThroughJSON() throws {
        let units = [
            AdUnit(placement: "a", format: .rewarded, adUnitIDs: ["id1", "id2"], timeoutSeconds: 7),
            AdUnit(placement: "b", format: .banner, adUnitID: "id3", enable: false, refreshSeconds: 30)
        ]

        let json = AdRemoteConfig.jsonString(for: units)
        let decoded = try JSONDecoder().decode([AdUnit].self, from: Data(json.utf8))

        XCTAssertEqual(decoded, units)
    }

    /// Id toàn khoảng trắng thì coi như không có, dù `enable` là true.
    func testBlankAdUnitIDIsNotUsable() {
        let unit = AdUnit(placement: "p", format: .interstitial, adUnitIDs: ["   ", ""])
        XCTAssertFalse(unit.isUsable)
        XCTAssertTrue(unit.usableAdUnitIDs.isEmpty)
    }

    /// Id rỗng nằm lẫn trong danh sách thì bị lọc, id còn lại vẫn dùng được —
    /// một dòng thừa trên console không được làm chết cả vị trí.
    func testBlankIDsAreFilteredOutOfWaterfall() {
        let unit = AdUnit(placement: "p", format: .interstitial, adUnitIDs: ["  ", " real ", ""])
        XCTAssertEqual(unit.usableAdUnitIDs, ["real"])
        XCTAssertTrue(unit.isUsable)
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

    /// Gọi hai lần cùng placement phải ra đúng một manager, để ad đã nạp không bị bỏ phí.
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

    /// Cấu hình đổi thì manager cũ phải bị bỏ, nếu không app sẽ chạy tiếp bằng danh sách
    /// id cũ cho tới lần khởi động sau.
    @MainActor
    func testManagerIsRebuiltWhenUnitChanges() {
        let ads = MonetAds.shared
        ads.configure(units: [
            AdUnit(placement: "t_change", format: .interstitial, adUnitIDs: ["id_cu"])
        ])
        let first = ads.interstitial("t_change")

        ads.configure(units: [
            AdUnit(placement: "t_change", format: .interstitial, adUnitIDs: ["id_moi", "id_du_phong"])
        ])
        let second = ads.interstitial("t_change")

        XCTAssertFalse(first === second)
        XCTAssertEqual(second?.adUnitIDs, ["id_moi", "id_du_phong"])
    }

    /// Thác nước phải tới được manager, không bị cắt còn mỗi id đầu.
    @MainActor
    func testManagerCarriesWholeWaterfall() {
        let ads = MonetAds.shared
        ads.configure(units: [
            AdUnit(placement: "t_fall", format: .rewarded, adUnitIDs: ["a", "b", "c"])
        ])

        XCTAssertEqual(ads.rewarded("t_fall")?.adUnitIDs, ["a", "b", "c"])
    }

    /// Đổi `enable` qua `configure` phải có hiệu lực ngay, và bật lại thì chạy tiếp.
    @MainActor
    func testEnableFlagTogglesPlacementThroughConfigure() {
        let ads = MonetAds.shared
        let on = AdUnit(placement: "t_toggle", format: .native, adUnitID: "ca-app-pub-1/native")
        let off = AdUnit(placement: "t_toggle", format: .native, adUnitID: "ca-app-pub-1/native", enable: false)

        ads.configure(units: [on])
        XCTAssertNotNil(ads.native("t_toggle"))

        ads.configure(units: [off])
        XCTAssertNil(ads.native("t_toggle"))

        ads.configure(units: [on])
        XCTAssertNotNil(ads.native("t_toggle"))
    }

    // MARK: - Premium

    /// Đặt/gỡ quyền premium qua đúng cái key mà `StoreKitManager.isPurchased` đọc,
    /// rồi trả `UserDefaults` về nguyên trạng để không rò sang test khác.
    @MainActor
    private func withPremium(_ isPremium: Bool, _ body: () -> Void) {
        let key = MonetConfig.entitlementKey
        let defaults = UserDefaults.standard
        let previous = defaults.bool(forKey: key)
        defaults.set(isPremium, forKey: key)
        defer { defaults.set(previous, forKey: key) }
        body()
    }

    /// User đã mua premium thì không placement nào phát ra manager — người đã trả tiền
    /// để gỡ quảng cáo mà vẫn thấy quảng cáo là hỏng.
    @MainActor
    func testPremiumUserGetsNoManager() {
        let ads = MonetAds.shared
        ads.configure(units: [
            AdUnit(placement: "t_prem", format: .interstitial, adUnitID: "ca-app-pub-1/inter"),
            AdUnit(placement: "t_prem_banner", format: .banner, adUnitID: "ca-app-pub-1/banner")
        ])
        XCTAssertNotNil(ads.interstitial("t_prem"), "chưa premium thì vẫn chạy bình thường")

        withPremium(true) {
            XCTAssertTrue(ads.isSuppressedByPremium)
            XCTAssertNil(ads.interstitial("t_prem"))
            XCTAssertNil(ads.banner("t_prem_banner"))
        }

        XCTAssertNotNil(ads.interstitial("t_prem"), "hết premium thì quảng cáo chạy lại")
    }

    /// App bán premium **không** kèm gỡ quảng cáo thì tắt cổng này đi được.
    @MainActor
    func testRespectsPremiumCanBeTurnedOff() {
        let ads = MonetAds.shared
        ads.configure(units: [
            AdUnit(placement: "t_keep_ads", format: .rewarded, adUnitID: "ca-app-pub-1/rewarded")
        ])

        withPremium(true) {
            ads.respectsPremium = false
            defer { ads.respectsPremium = true }

            XCTAssertFalse(ads.isSuppressedByPremium)
            XCTAssertNotNil(ads.rewarded("t_keep_ads"))
        }
    }
}
