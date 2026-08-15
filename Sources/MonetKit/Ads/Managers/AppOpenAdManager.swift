//
//  AppOpenAdManager.swift
//  MonetKit
//

import UIKit
import GoogleMobileAds

/// Quản lý app open ad cho **một** vị trí, có thể gồm nhiều ad unit id.
///
/// Khác interstitial ở đúng một điểm: AdMob quy định app open ad chỉ dùng được trong
/// 4 giờ kể từ lúc nạp. Quá hạn thì `isReady` trả `false` và lần nạp kế tiếp sẽ xin ad
/// mới, thay vì present một ad đã chết.
@MainActor
@Observable
public final class AppOpenAdManager {

    /// Thời hạn dùng của app open ad theo quy định của AdMob.
    public static let validityDuration: TimeInterval = 4 * 60 * 60

    public let placement: String
    public let adUnitIDs: [String]

    public var autoReloadAfterShow: Bool = false

    public private(set) var state: AdLoadState = .idle

    private let core: FullScreenAdCore

    public init(unit: AdUnit) {
        self.placement = unit.placement
        self.adUnitIDs = unit.usableAdUnitIDs
        self.core = FullScreenAdCore(
            placement: unit.placement,
            format: .appOpen,
            adUnitIDs: unit.usableAdUnitIDs,
            timeout: unit.resolvedTimeout,
            validity: Self.validityDuration,
            respectsAdInterval: true
        ) { adUnitID, proxy in
            let ad = try await AppOpenAd.load(with: adUnitID, request: Request())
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

    /// `false` cả khi ad đã nạp nhưng quá 4 giờ.
    public var isReady: Bool { core.isReady }

    public var isLoading: Bool { core.isLoading }

    public var loadedAdUnitID: String? { core.loadedAdUnitID }

    @discardableResult
    public func load() async -> Bool {
        await core.load()
    }

    /// Nạp nếu cần rồi show, chờ tối đa `timeoutSeconds` của vị trí.
    ///
    /// Ở màn splash thì đây là hành vi cần: hết giờ mà chưa có ad thì trả `.notReady`
    /// và app cứ vào màn chính, không bắt người dùng ngồi nhìn splash thêm.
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

    public func discard() {
        core.discard()
    }
}
