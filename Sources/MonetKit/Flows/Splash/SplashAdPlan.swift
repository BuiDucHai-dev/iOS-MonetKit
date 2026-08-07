//
//  SplashAdPlan.swift
//  MonetKit
//

import Foundation

@MainActor
public enum SplashAdPlan {

    public static let chainKey = "splash"

    public static var order: [String] {
        guard let chain else { return defaultOrder }
        return chain.usableOrder
    }

    static var chain: AdChain? {
        MonetAds.shared.chain(for: chainKey)
    }
    
    public static let bannerPlacement = "splash_ban"
    
    public static let defaultOrder = [
        "ads_splash",        // app open
        "ads_splash_inter",  // interstitial, lót cho app open
        "ads_splash_na"      // native toàn màn hình, mắt xích cuối
    ]
    public static var noAdDelaySeconds: TimeInterval {
        chain?.noAdDelaySeconds ?? defaultNoAdDelaySeconds
    }

    public static let defaultNoAdDelaySeconds: TimeInterval = 1.5
    public static let afterAdDelaySeconds: TimeInterval = 0.5

    /// Kịch bản mặc định dạng ``AdChain``, để app đăng ký làm default cho Remote Config.
    public static var defaultChain: AdChain {
        AdChain(order: defaultOrder, noAdDelaySeconds: defaultNoAdDelaySeconds)
    }
}
