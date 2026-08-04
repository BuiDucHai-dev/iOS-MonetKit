//
//  InterstitialAdManager.swift
//  MonetKit
//

import UIKit
import GoogleMobileAds

/// Quản lý interstitial cho **một** ad unit.
///
///     let inter = InterstitialAdManager(adUnitID: "ca-app-pub-.../...")
///     await inter.load()
///     let result = await inter.show()      // chờ tới lúc người dùng đóng
@MainActor
@Observable
public final class InterstitialAdManager {

    public let adUnitID: String

    /// Tự nạp sẵn ad kế tiếp ngay sau khi show xong.
    public var autoReloadAfterShow: Bool = true

    public private(set) var state: AdLoadState = .idle

    private let core: FullScreenAdCore

    public init(adUnitID: String) {
        self.adUnitID = adUnitID
        self.core = FullScreenAdCore { proxy in
            let ad = try await InterstitialAd.load(with: adUnitID, request: Request())
            ad.fullScreenContentDelegate = proxy
            return PreparedFullScreenAd(ad: ad) { viewController, _ in
                ad.present(from: viewController)
            }
        }
        core.onStateChange = { [weak self] newState in
            self?.state = newState
        }
    }

    public var isReady: Bool { core.isReady }

    @discardableResult
    public func load() async -> Bool {
        await core.load()
    }

    /// Show rồi chờ người dùng đóng. `viewController` để `nil` thì tự tìm màn đang trên cùng.
    @discardableResult
    public func show(from viewController: UIViewController? = nil) async -> AdShowResult {
        let result = await core.show(from: viewController)
        if autoReloadAfterShow, result.didShow {
            Task { await load() }
        }
        return result
    }

    /// Bỏ ad đang giữ.
    public func discard() {
        core.discard()
    }
}
