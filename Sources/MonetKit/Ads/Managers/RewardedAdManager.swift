//
//  RewardedAdManager.swift
//  MonetKit
//

import UIKit
import GoogleMobileAds

/// Quản lý rewarded ad cho **một** vị trí, có thể gồm nhiều ad unit id.
///
/// Điểm khác hai loại toàn màn hình còn lại: người dùng đóng ad **không** đồng nghĩa
/// với việc được thưởng. Phần thưởng chỉ có khi SDK gọi `userDidEarnRewardHandler`,
/// và nó được trả kèm trong `.dismissed(reward:)` — nơi gọi phải kiểm tra `reward`
/// trước khi cộng thưởng:
///
///     let result = await rewarded.show()
///     guard let reward = result.reward else { return }   // hết timeout hoặc user bỏ ngang
///     grant(amount: reward.amount)
///
/// Đây cũng là loại hay dùng để mở khoá tính năng, nên nhớ: `.notReady` (hết timeout,
/// không nạp được ad) thì **không** được mở khoá.
@MainActor
@Observable
public final class RewardedAdManager {

    public let placement: String
    public let adUnitIDs: [String]

    public var autoReloadAfterShow: Bool = true

    public private(set) var state: AdLoadState = .idle

    private let core: FullScreenAdCore
    private let timeout: TimeInterval

    public init(unit: AdUnit) {
        self.placement = unit.placement
        self.adUnitIDs = unit.usableAdUnitIDs
        self.timeout = unit.resolvedTimeout
        self.core = FullScreenAdCore(
            placement: unit.placement,
            format: .rewarded,
            adUnitIDs: unit.usableAdUnitIDs,
            timeout: unit.resolvedTimeout
        ) { adUnitID, proxy in
            let ad = try await RewardedAd.load(with: adUnitID, request: Request())
            ad.fullScreenContentDelegate = proxy
            return PreparedFullScreenAd(
                ad: ad,
                sourceName: ad.responseInfo.loadedAdNetworkResponseInfo?.adSourceName
            ) { viewController, reportReward in
                ad.present(from: viewController) {
                    let reward = ad.adReward
                    reportReward(
                        MonetAdReward(type: reward.type, amount: reward.amount.decimalValue)
                    )
                }
            }
        }
        core.onStateChange = { [weak self] newState in
            self?.state = newState
        }
    }

    public var isReady: Bool { core.isReady }

    public var isLoading: Bool { core.isLoading }

    public var loadedAdUnitID: String? { core.loadedAdUnitID }

    @discardableResult
    public func load() async -> Bool {
        await core.load()
    }

    /// Nạp nếu cần rồi show, chờ tối đa `timeoutSeconds` của vị trí.
    /// Đọc `result.reward` để biết có được thưởng hay không.
    ///
    /// `loadingOverlay: true` thì suốt khoảng chờ nạp sẽ có màn chờ (trắng 80% +
    /// progress bar) phủ toàn app qua ``AdLoadingOverlay``; ad sẵn rồi thì không
    /// hiện gì. Overlay gỡ ngay trước khi ad present hoặc khi nạp hỏng.
    @discardableResult
    public func show(
        from viewController: UIViewController? = nil,
        loadingOverlay: Bool = false
    ) async -> AdShowResult {
        if loadingOverlay, !core.isReady {
            AdLoadingOverlay.show(duration: timeout)
            let loaded = await core.load()
            AdLoadingOverlay.hide()
            guard loaded else { return .notReady }
        }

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
