//
//  MonetAds.swift
//  MonetKit
//

import Foundation
import GoogleMobileAds

/// Cửa vào của tầng quảng cáo: khởi động SDK, giữ danh mục `AdUnit`, và phát ra
/// manager tương ứng cho từng placement.
///
///     await MonetAds.shared.start()
///     AdRemoteConfig.loadAndApply()
///
///     await MonetAds.shared.interstitial("home_inter")?.load()
///     await MonetAds.shared.interstitial("home_inter")?.show()
///
/// Placement chưa khai trong cấu hình, hoặc khai sai format, thì trả `nil` — cùng quy ước
/// với paywall: chỗ nào chưa ai cấu hình thì không có quảng cáo nào tự mọc ra.
@MainActor
@Observable
public final class MonetAds {

    public static let shared = MonetAds()

    private init() {}

    public private(set) var isStarted = false

    /// Danh mục vị trí quảng cáo, khoá theo `placement`.
    public private(set) var units: [String: AdUnit] = [:]

    @ObservationIgnored private var interstitials: [String: InterstitialAdManager] = [:]
    @ObservationIgnored private var appOpens: [String: AppOpenAdManager] = [:]
    @ObservationIgnored private var rewardeds: [String: RewardedAdManager] = [:]
    @ObservationIgnored private var banners: [String: BannerAdManager] = [:]
    @ObservationIgnored private var natives: [String: NativeAdManager] = [:]

    // MARK: - Khởi động

    /// Khởi động Google Mobile Ads SDK. Gọi một lần lúc launch, càng sớm càng tốt.
    /// Gọi lại nhiều lần là no-op.
    public func start() async {
        guard !isStarted else { return }
        _ = await MobileAds.shared.start()
        isStarted = true
    }

    // MARK: - Danh mục

    /// Nạp hoặc cập nhật danh mục vị trí quảng cáo.
    /// Vị trí nào đổi ad unit id thì manager cũ bị bỏ, lần gọi sau dựng manager mới.
    public func configure(units newUnits: [AdUnit]) {
        for unit in newUnits {
            if let existing = units[unit.placement], existing.adUnitID != unit.adUnitID {
                invalidateManagers(for: unit.placement)
            }
            units[unit.placement] = unit
        }
    }

    public func unit(for placement: String) -> AdUnit? {
        units[placement]
    }

    private func invalidateManagers(for placement: String) {
        interstitials[placement] = nil
        appOpens[placement] = nil
        rewardeds[placement] = nil
        banners[placement] = nil
        natives[placement] = nil
    }

    /// Ad unit id dùng được cho placement này, đúng format yêu cầu. `nil` nếu chưa khai,
    /// bị tắt, hoặc khai nhầm loại.
    private func usableAdUnitID(_ placement: String, _ format: MonetAdFormat) -> String? {
        guard let unit = units[placement], unit.format == format, unit.isUsable else { return nil }
        return unit.adUnitID
    }

    // MARK: - Manager theo placement

    public func interstitial(_ placement: String) -> InterstitialAdManager? {
        guard let adUnitID = usableAdUnitID(placement, .interstitial) else { return nil }
        if let existing = interstitials[placement] { return existing }
        let manager = InterstitialAdManager(adUnitID: adUnitID)
        interstitials[placement] = manager
        return manager
    }

    public func appOpen(_ placement: String) -> AppOpenAdManager? {
        guard let adUnitID = usableAdUnitID(placement, .appOpen) else { return nil }
        if let existing = appOpens[placement] { return existing }
        let manager = AppOpenAdManager(adUnitID: adUnitID)
        appOpens[placement] = manager
        return manager
    }

    public func rewarded(_ placement: String) -> RewardedAdManager? {
        guard let adUnitID = usableAdUnitID(placement, .rewarded) else { return nil }
        if let existing = rewardeds[placement] { return existing }
        let manager = RewardedAdManager(adUnitID: adUnitID)
        rewardeds[placement] = manager
        return manager
    }

    public func banner(_ placement: String) -> BannerAdManager? {
        guard let adUnitID = usableAdUnitID(placement, .banner) else { return nil }
        if let existing = banners[placement] { return existing }
        let manager = BannerAdManager(adUnitID: adUnitID)
        banners[placement] = manager
        return manager
    }

    public func native(_ placement: String) -> NativeAdManager? {
        guard let adUnitID = usableAdUnitID(placement, .native) else { return nil }
        if let existing = natives[placement] { return existing }
        let manager = NativeAdManager(adUnitID: adUnitID)
        natives[placement] = manager
        return manager
    }
}
