//
//  FullScreenAdDelegateProxy.swift
//  MonetKit
//

import GoogleMobileAds

/// Cầu nối từ delegate `@objc` của Google Mobile Ads sang closure Swift.
///
/// Tách riêng để ba manager toàn màn hình (interstitial / app open / rewarded)
/// khỏi phải kế thừa `NSObject` và khỏi lặp lại cùng một khối delegate.
/// Các method của `FullScreenContentDelegate` đều được SDK khai `NS_SWIFT_UI_ACTOR`,
/// nên class này đứng trên `@MainActor` là khớp, không cần hop luồng.
@MainActor
final class FullScreenAdDelegateProxy: NSObject, FullScreenContentDelegate {

    var onImpression: (() -> Void)?
    var onClick: (() -> Void)?
    var onWillPresent: (() -> Void)?
    var onDismiss: (() -> Void)?
    var onFailToPresent: ((Error) -> Void)?

    /// Gỡ toàn bộ handler của một lần show, tránh lần show sau ăn nhầm callback cũ.
    func clearShowHandlers() {
        onImpression = nil
        onClick = nil
        onWillPresent = nil
        onDismiss = nil
        onFailToPresent = nil
    }

    func adDidRecordImpression(_ ad: any FullScreenPresentingAd) {
        onImpression?()
    }

    func adDidRecordClick(_ ad: any FullScreenPresentingAd) {
        onClick?()
    }

    func adWillPresentFullScreenContent(_ ad: any FullScreenPresentingAd) {
        onWillPresent?()
    }

    func adDidDismissFullScreenContent(_ ad: any FullScreenPresentingAd) {
        onDismiss?()
    }

    func ad(_ ad: any FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: any Error) {
        onFailToPresent?(error)
    }
}
