//
//  AppOpenAdManager.swift
//  MonetKit
//

import UIKit
import GoogleMobileAds

/// Quản lý app open ad cho **một** ad unit.
///
/// Khác interstitial ở đúng một điểm: AdMob quy định app open ad chỉ dùng được trong
/// 4 giờ kể từ lúc load. Quá hạn thì `isReady` trả `false` và lần `load()` kế tiếp
/// sẽ xin ad mới, thay vì present một ad đã chết.
@MainActor
@Observable
public final class AppOpenAdManager {

    /// Thời hạn dùng của app open ad theo quy định của AdMob.
    public static let validityDuration: TimeInterval = 4 * 60 * 60

    public let adUnitID: String

    public var autoReloadAfterShow: Bool = true

    public private(set) var state: AdLoadState = .idle

    private let core: FullScreenAdCore

    public init(adUnitID: String) {
        self.adUnitID = adUnitID
        self.core = FullScreenAdCore(validity: Self.validityDuration) { proxy in
            let ad = try await AppOpenAd.load(with: adUnitID, request: Request())
            ad.fullScreenContentDelegate = proxy
            return PreparedFullScreenAd(ad: ad) { viewController, _ in
                ad.present(from: viewController)
            }
        }
        core.onStateChange = { [weak self] newState in
            self?.state = newState
        }
    }

    /// `false` cả khi ad đã load nhưng quá 4 giờ.
    public var isReady: Bool { core.isReady }

    @discardableResult
    public func load() async -> Bool {
        await core.load()
    }

    @discardableResult
    public func show(from viewController: UIViewController? = nil) async -> AdShowResult {
        let result = await core.show(from: viewController)
        if autoReloadAfterShow, result.didShow {
            Task { await load() }
        }
        return result
    }

    public func discard() {
        core.discard()
    }
}
