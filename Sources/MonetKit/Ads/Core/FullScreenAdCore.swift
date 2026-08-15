//
//  FullScreenAdCore.swift
//  MonetKit
//

import UIKit
import GoogleMobileAds

/// Một ad toàn màn hình đã load xong, kèm luôn cách present chính nó.
///
/// Gói `present` cùng ad để `FullScreenAdCore` không phải ép kiểu ngược về
/// `InterstitialAd` / `AppOpenAd` / `RewardedAd`: mỗi manager tự khép kín phần biết
/// kiểu cụ thể của mình trong closure.
struct PreparedFullScreenAd {
    let ad: any FullScreenPresentingAd

    /// Tên nguồn ad thắng lượt nạp (`adSourceName` từ response info), cho `ad_source`
    /// của event analytics. `nil` thì analytics rơi về "admob".
    let sourceName: String?

    /// - Parameter reportReward: chỉ rewarded ad gọi tới, khi người dùng xem đủ điều kiện.
    let present: (_ viewController: UIViewController, _ reportReward: @escaping (MonetAdReward) -> Void) -> Void

    init(
        ad: any FullScreenPresentingAd,
        sourceName: String? = nil,
        present: @escaping (_ viewController: UIViewController, _ reportReward: @escaping (MonetAdReward) -> Void) -> Void
    ) {
        self.ad = ad
        self.sourceName = sourceName
        self.present = present
    }
}

/// Phần chung của ba loại quảng cáo toàn màn hình: chạy thác nước ad unit id, giữ ad
/// đã nạp, chống nạp trùng, theo dõi hết hạn, và biến vòng đời delegate thành một lời
/// gọi `await` duy nhất.
///
/// Đây là chỗ để đúng một lần cái logic mà interstitial, app open và rewarded đều cần —
/// ba manager bên ngoài chỉ còn phần khác nhau thật sự là cách nạp và cách present.
@MainActor
final class FullScreenAdCore {

    typealias Load = (
        _ adUnitID: String,
        _ delegate: FullScreenAdDelegateProxy
    ) async throws -> PreparedFullScreenAd

    private let loadAd: Load
    private let proxy = FullScreenAdDelegateProxy()

    /// Vị trí và loại quảng cáo — chỉ dùng cho analytics (`show_ads_iaa` / `click_ads_iaa`).
    private let placement: String
    private let format: MonetAdFormat

    /// Thác nước ad unit id, thử lần lượt tới khi có một cái nạp được.
    let adUnitIDs: [String]

    /// Trần thời gian chờ nạp. Hết giờ thì nơi gọi đi tiếp, còn lần nạp vẫn chạy nốt.
    let timeout: TimeInterval

    /// Thời hạn dùng của ad sau khi nạp. `nil` là không hết hạn.
    private let validity: TimeInterval?

    /// Có tham gia luật khoảng cách ``AdSettings/interAppOpenIntervalSeconds`` không.
    ///
    /// Interstitial và app open bật (hai loại chen ngang không do người dùng chọn);
    /// rewarded tắt — người dùng chủ động bấm xem thì phải được xem, và lượt xem đó
    /// cũng không làm mới đồng hồ của hai loại kia.
    private let respectsAdInterval: Bool

    private var prepared: PreparedFullScreenAd?
    private var loadedAt: Date?
    private var loadTask: Task<Bool, Never>?
    private var showContinuation: CheckedContinuation<AdShowResult, Never>?
    private var rewardOfCurrentShow: MonetAdReward?

    /// Id đã nạp được ad ở lần gần nhất — để biết thác nước dừng ở đâu.
    private(set) var loadedAdUnitID: String?

    private(set) var state: AdLoadState = .idle {
        didSet {
            guard oldValue != state else { return }
            onStateChange?(state)
        }
    }

    /// Manager bên ngoài gắn vào để mirror state ra ngoài cho SwiftUI.
    var onStateChange: ((AdLoadState) -> Void)?

    init(
        placement: String,
        format: MonetAdFormat,
        adUnitIDs: [String],
        timeout: TimeInterval,
        validity: TimeInterval? = nil,
        respectsAdInterval: Bool = false,
        load: @escaping Load
    ) {
        self.placement = placement
        self.format = format
        self.adUnitIDs = adUnitIDs
        self.timeout = timeout
        self.validity = validity
        self.respectsAdInterval = respectsAdInterval
        self.loadAd = load
    }

    // MARK: - Trạng thái

    /// Có ad dùng được ngay, chưa hết hạn.
    var isReady: Bool {
        guard prepared != nil else { return false }
        guard let validity, let loadedAt else { return true }
        return Date().timeIntervalSince(loadedAt) < validity
    }

    /// Đang có một lần nạp chạy dở.
    var isLoading: Bool { loadTask != nil }

    /// Bỏ ad đang giữ. Dùng khi ad hết hạn hoặc khi app muốn nạp lại từ đầu.
    func discard() {
        prepared = nil
        loadedAt = nil
        loadedAdUnitID = nil
        if state == .ready { state = .idle }
    }

    // MARK: - Load

    /// Nạp ad, chờ tối đa `timeout`.
    ///
    /// Đã có ad sẵn thì trả `true` ngay, không gọi lại SDK. Đang nạp dở thì cùng chờ lần
    /// nạp đó chứ không bắn thêm request. Hết giờ thì trả `false` nhưng lần nạp **vẫn
    /// chạy tiếp** — ad về muộn vẫn nằm sẵn cho lần sau.
    @discardableResult
    func load() async -> Bool {
        if isReady { return true }

        // Có ad nhưng đã hết hạn: bỏ đi rồi nạp lại.
        if prepared != nil { discard() }

        if let loadTask {
            return await withAdTimeout(seconds: timeout, fallback: false) {
                await loadTask.value
            }
        }

        state = .loading
        let task = Task { @MainActor [weak self] () -> Bool in
            guard let self else { return false }
            return await self.runWaterfall()
        }
        loadTask = task

        return await withAdTimeout(seconds: timeout, fallback: false) {
            await task.value
        }
    }

    /// Thử từng ad unit id theo đúng thứ tự khai, dừng ở id đầu tiên nạp được.
    /// Hỏng hết thì `state` mang lỗi của lần thử cuối.
    private func runWaterfall() async -> Bool {
        defer { loadTask = nil }

        var lastError: String?

        for adUnitID in adUnitIDs {
            do {
                let result = try await loadAd(adUnitID, proxy)
                prepared = result
                loadedAt = Date()
                loadedAdUnitID = adUnitID
                state = .ready
                return true
            } catch {
                lastError = error.localizedDescription
            }
        }

        prepared = nil
        loadedAt = nil
        loadedAdUnitID = nil
        state = .failed(lastError ?? "Vị trí này không có ad unit id nào dùng được.")
        return false
    }

    // MARK: - Show

    /// Nạp nếu cần rồi show, chờ tới lúc người dùng đóng.
    ///
    /// Đây là API nên dùng ở hầu hết chỗ gọi: nó gộp "đợi ad tới khi hết timeout" vào
    /// một lời gọi, và trả `.notReady` khi hết giờ mà chưa có ad — nơi gọi cứ đi tiếp.
    func showWhenReady(from viewController: UIViewController?) async -> AdShowResult {
        if !isReady {
            guard await load() else { return .notReady }
        }
        return await show(from: viewController)
    }

    /// Present ad **đang có sẵn** rồi chờ tới lúc người dùng đóng.
    ///
    /// Không tự nạp: chưa có ad thì trả `.notReady` ngay. Ad toàn màn hình chỉ dùng được
    /// một lần nên nó được nhả khỏi cache ngay khi bắt đầu present — không ai show lại
    /// được cùng một instance.
    func show(from viewController: UIViewController?) async -> AdShowResult {
        guard !MonetAds.shared.isPresentingFullScreenAd else {
            return .failedToPresent("Đang có một quảng cáo toàn màn hình khác hiển thị.")
        }

        guard !PaywallManager.shared.isPaywallShowing else {
            return .failedToPresent("Paywall đang hiển thị.")
        }

        if respectsAdInterval, MonetAds.shared.isInInterAppOpenCooldown {
            return .failedToPresent("Chưa qua khoảng cách tối thiểu giữa hai quảng cáo.")
        }

        guard isReady, let prepared else {
            // Giữ ad hết hạn lại chẳng để làm gì.
            if self.prepared != nil { discard() }
            return .notReady
        }

        guard let presenter = viewController ?? MonetPresenter.topViewController() else {
            return .failedToPresent("Không tìm thấy view controller đang hiển thị.")
        }

        self.prepared = nil
        self.loadedAt = nil
        self.loadedAdUnitID = nil
        self.rewardOfCurrentShow = nil
        state = .idle

        MonetAds.shared.beginPresentingFullScreen()

        return await withCheckedContinuation { continuation in
            showContinuation = continuation

            proxy.onDismiss = { [weak self] in
                guard let self else { return }
                self.finishShow(.dismissed(reward: self.rewardOfCurrentShow))
            }
            proxy.onFailToPresent = { [weak self] error in
                self?.finishShow(.failedToPresent(error.localizedDescription))
            }

            let source = prepared.sourceName
            proxy.onImpression = { [weak self] in
                guard let self else { return }
                MonetAnalytics.logAdImpression(format: self.format, placement: self.placement, source: source)
            }
            proxy.onClick = { [weak self] in
                guard let self else { return }
                MonetAnalytics.logAdClick(format: self.format, placement: self.placement, source: source)
            }

            prepared.present(presenter) { [weak self] reward in
                self?.rewardOfCurrentShow = reward
            }
        }
    }

    /// Chốt kết quả cho lần show hiện tại. Gọi lại lần nữa là no-op — chặn việc
    /// SDK bắn cả `didFailToPresent` lẫn `didDismiss` làm resume continuation hai lần.
    private func finishShow(_ result: AdShowResult) {
        guard let continuation = showContinuation else { return }
        showContinuation = nil
        proxy.clearShowHandlers()
        MonetAds.shared.endPresentingFullScreen()

        // Chỉ lượt hiện *thành công* mới làm mới đồng hồ khoảng cách — present hỏng
        // thì người dùng chưa thấy gì, không có lý do bắt lượt sau chờ.
        if respectsAdInterval, case .dismissed = result {
            MonetAds.shared.markInterAppOpenDismissed()
        }

        continuation.resume(returning: result)
    }
}
