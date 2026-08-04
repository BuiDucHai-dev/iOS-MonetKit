//
//  RewardedAdManager.swift
//  MonetKit
//

import UIKit
import GoogleMobileAds

/// Quản lý rewarded ad cho **một** ad unit.
///
/// Điểm khác hai loại toàn màn hình còn lại: người dùng đóng ad **không** đồng nghĩa
/// với việc được thưởng. Phần thưởng chỉ có khi SDK gọi `userDidEarnRewardHandler`,
/// và nó được trả kèm trong `.dismissed(reward:)` — nơi gọi phải kiểm tra `reward`
/// trước khi cộng thưởng:
///
///     let result = await rewarded.show()
///     if let reward = result.reward {
///         grant(amount: reward.amount)
///     }
@MainActor
@Observable
public final class RewardedAdManager {

    public let adUnitID: String

    public var autoReloadAfterShow: Bool = true

    public private(set) var state: AdLoadState = .idle

    private let core: FullScreenAdCore

    public init(adUnitID: String) {
        self.adUnitID = adUnitID
        self.core = FullScreenAdCore { proxy in
            let ad = try await RewardedAd.load(with: adUnitID, request: Request())
            ad.fullScreenContentDelegate = proxy
            return PreparedFullScreenAd(ad: ad) { viewController, reportReward in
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

    @discardableResult
    public func load() async -> Bool {
        await core.load()
    }

    /// Show rồi chờ đóng. Đọc `result.reward` để biết có được thưởng hay không.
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
