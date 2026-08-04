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

    /// - Parameter reportReward: chỉ rewarded ad gọi tới, khi người dùng xem đủ điều kiện.
    let present: (_ viewController: UIViewController, _ reportReward: @escaping (MonetAdReward) -> Void) -> Void
}

/// Phần chung của ba loại quảng cáo toàn màn hình: giữ ad, chống load trùng,
/// theo dõi hết hạn, và biến vòng đời delegate thành một lời gọi `await` duy nhất.
///
/// Đây là chỗ để đúng một lần cái logic mà interstitial, app open và rewarded đều cần —
/// ba manager bên ngoài chỉ còn phần khác nhau thật sự là cách load và cách present.
@MainActor
final class FullScreenAdCore {

    typealias Load = (_ delegate: FullScreenAdDelegateProxy) async throws -> PreparedFullScreenAd

    private let loadAd: Load
    private let proxy = FullScreenAdDelegateProxy()

    /// Thời hạn dùng của ad sau khi load. `nil` là không hết hạn.
    private let validity: TimeInterval?

    private var prepared: PreparedFullScreenAd?
    private var loadedAt: Date?
    private var loadTask: Task<Bool, Never>?
    private var showContinuation: CheckedContinuation<AdShowResult, Never>?
    private var rewardOfCurrentShow: MonetAdReward?

    private(set) var state: AdLoadState = .idle {
        didSet {
            guard oldValue != state else { return }
            onStateChange?(state)
        }
    }

    /// Manager bên ngoài gắn vào để mirror state ra ngoài cho SwiftUI.
    var onStateChange: ((AdLoadState) -> Void)?

    init(validity: TimeInterval? = nil, load: @escaping Load) {
        self.validity = validity
        self.loadAd = load
    }

    // MARK: - Trạng thái

    var isReady: Bool {
        guard prepared != nil else { return false }
        guard let validity, let loadedAt else { return true }
        return Date().timeIntervalSince(loadedAt) < validity
    }

    /// Bỏ ad đang giữ. Dùng khi ad hết hạn hoặc khi app muốn nạp lại từ đầu.
    func discard() {
        prepared = nil
        loadedAt = nil
        if state == .ready { state = .idle }
    }

    // MARK: - Load

    /// Nạp ad. Gọi nhiều lần cùng lúc thì tất cả cùng chờ một lần nạp, không bắn nhiều request.
    @discardableResult
    func load() async -> Bool {
        if isReady { return true }

        // Có ad nhưng đã hết hạn: bỏ đi rồi nạp lại.
        if prepared != nil { discard() }

        if let loadTask { return await loadTask.value }

        state = .loading
        let task = Task { @MainActor [loadAd, proxy] () -> Bool in
            do {
                let result = try await loadAd(proxy)
                self.prepared = result
                self.loadedAt = Date()
                self.state = .ready
                return true
            } catch {
                self.prepared = nil
                self.loadedAt = nil
                self.state = .failed(error.localizedDescription)
                return false
            }
        }
        loadTask = task
        let success = await task.value
        loadTask = nil
        return success
    }

    // MARK: - Show

    /// Present ad rồi **chờ tới lúc người dùng đóng**, trả về kết quả.
    ///
    /// Ad toàn màn hình chỉ dùng được một lần, nên nó được nhả ra ngay khi bắt đầu
    /// present — không ai show lại được cùng một instance.
    func show(from viewController: UIViewController?) async -> AdShowResult {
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
        self.rewardOfCurrentShow = nil
        state = .idle

        return await withCheckedContinuation { continuation in
            showContinuation = continuation

            proxy.onDismiss = { [weak self] in
                guard let self else { return }
                self.finishShow(.dismissed(reward: self.rewardOfCurrentShow))
            }
            proxy.onFailToPresent = { [weak self] error in
                self?.finishShow(.failedToPresent(error.localizedDescription))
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
        continuation.resume(returning: result)
    }
}
