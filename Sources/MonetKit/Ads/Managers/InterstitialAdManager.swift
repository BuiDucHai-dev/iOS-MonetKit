//
//  InterstitialAdManager.swift
//  MonetKit
//

import UIKit
import GoogleMobileAds

/// Quản lý interstitial cho **một** vị trí, có thể gồm nhiều ad unit id.
///
///     let inter = MonetAds.shared.interstitial("home_inter")
///     await inter?.load()                  // nạp sẵn từ trước
///     let result = await inter?.show()     // chờ tới lúc người dùng đóng
///
/// `show()` tự nạp nếu chưa có ad, và chỉ chờ tối đa `timeoutSeconds` của vị trí đó.
/// Hết giờ thì trả `.notReady` — nơi gọi tự quyết định đi tiếp hay dừng.
@MainActor
@Observable
public final class InterstitialAdManager {

    public let placement: String
    public let adUnitIDs: [String]

    /// Tự nạp sẵn ad kế tiếp ngay sau khi show xong.
    public var autoReloadAfterShow: Bool = true

    public private(set) var state: AdLoadState = .idle

    private let core: FullScreenAdCore

    public init(unit: AdUnit) {
        self.placement = unit.placement
        self.adUnitIDs = unit.usableAdUnitIDs
        self.core = FullScreenAdCore(
            placement: unit.placement,
            format: .interstitial,
            adUnitIDs: unit.usableAdUnitIDs,
            timeout: unit.resolvedTimeout,
            respectsAdInterval: true
        ) { adUnitID, proxy in
            let ad = try await InterstitialAd.load(with: adUnitID, request: Request())
            ad.fullScreenContentDelegate = proxy
            return PreparedFullScreenAd(
                ad: ad,
                sourceName: ad.responseInfo.loadedAdNetworkResponseInfo?.adSourceName
            ) { viewController, _ in
                ad.present(from: viewController)
            }
        }
        core.onStateChange = { [weak self] newState in
            self?.state = newState
        }
    }

    /// Có ad nằm sẵn trong cache, show được ngay.
    public var isReady: Bool { core.isReady }

    /// Đang nạp dở. Gọi `load()` lúc này sẽ chờ chung lần nạp đó chứ không bắn thêm request.
    public var isLoading: Bool { core.isLoading }

    /// Id đã nạp được ad ở lần gần nhất trong thác nước.
    public var loadedAdUnitID: String? { core.loadedAdUnitID }

    /// Nạp sẵn ad. Đã có ad hoặc đang nạp thì không gọi lại SDK.
    @discardableResult
    public func load() async -> Bool {
        await core.load()
    }

    /// Nạp nếu cần rồi show, chờ tới lúc người dùng đóng.
    /// `viewController` để `nil` thì tự tìm màn đang trên cùng.
    @discardableResult
    public func show(from viewController: UIViewController? = nil) async -> AdShowResult {
        let result = await core.showWhenReady(from: viewController)
        if autoReloadAfterShow, result.didShow {
            Task { await load() }
        }
        return result
    }

    /// Chỉ show khi ad đã nằm sẵn, không chờ nạp một giây nào.
    @discardableResult
    public func showIfReady(from viewController: UIViewController? = nil) async -> AdShowResult {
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
