//
//  GoogleAdProvider.swift
//  MonetKit
//

import UIKit

/// Implementation tham chiếu / cơ sở cho Google Mobile Ads (AdMob).
/// Các app có thể sử dụng class này hoặc custom provider riêng dựa trên `AdProvider`.
open class GoogleAdProvider: AdProvider, @unchecked Sendable {
    public let network: AdNetwork = .google

    private var loadedAds: [String: Any] = [:]

    public init() {}

    open func initialize() async -> Bool {
        print("[GoogleAdProvider] Initializing Google Mobile Ads SDK...")
        // Tích hợp GADMobileAds.sharedInstance().start() ở đây
        return true
    }

    open func loadAd(placement: AdPlacement, adUnitID: String) async -> Bool {
        print("[GoogleAdProvider] Loading Google Ad for placement '\(placement.id)', UnitID: '\(adUnitID)'")
        // Giả lập load ad hoặc gọi GADAppOpenAd / GADInterstitialAd / GADBannerView
        return true
    }

    open func isAdReady(placement: AdPlacement) -> Bool {
        return loadedAds[placement.id] != nil
    }

    @MainActor
    open func showAd(placement: AdPlacement, from viewController: UIViewController) async -> Bool {
        print("[GoogleAdProvider] Showing Google Ad for placement '\(placement.id)'")
        // Giả lập trình diễn quảng cáo
        loadedAds.removeValue(forKey: placement.id)
        return true
    }
}
