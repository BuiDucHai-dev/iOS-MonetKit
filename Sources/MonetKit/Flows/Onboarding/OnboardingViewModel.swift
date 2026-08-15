//
//  OnboardingViewModel.swift
//  MonetKit
//

import Foundation
import Combine

/// Giữ vòng đời onboarding: trang đang mở và bước paywall ở cuối.
/// Tách hẳn khỏi giao diện — app tự vẽ.
@MainActor
public final class OnboardingViewModel: ObservableObject {
    @Published public private(set) var currentPage: Int

    /// Bật lên đúng một lần, sau khi paywall (nếu có) đã đóng.
    @Published public private(set) var isFinished = false

    public let config: OnboardingFlowConfig

    private var didFinish = false

    /// Đang hiện native chèn giữa. Chặn cú bấm thứ hai lật thêm một trang trong lúc ad
    /// còn trên màn.
    private var isPresentingInterlude = false

    /// Khoảng lặng để animation đóng paywall chạy hết trước khi present tiếp
    /// (interstitial kết thúc) hay đổi màn — present lên một view controller đang
    /// dismiss là trượt lượt hiển thị.
    ///
    /// Animation dismiss của iOS dài ~0.35s; 0.4s là đủ lắng. Đặt dài hơn thì người
    /// dùng ngồi nhìn một khoảng chết giữa paywall và interstitial.
    private static let paywallDismissSettleNanoseconds: UInt64 = 400 * 1_000_000

    public init(config: OnboardingFlowConfig = OnboardingFlowConfig()) {
        self.config = config
        self.currentPage = 0
    }

    public var isFirstPage: Bool { currentPage <= 0 }

    public var isLastPage: Bool { currentPage >= config.totalPage - 1 }

    /// Bó gọn state + hành vi để đưa xuống view của app.
    public var context: OnboardingContext {
        OnboardingContext(
            currentPage: currentPage,
            totalPage: config.totalPage,
            next: { [weak self] in self?.next() },
            previous: { [weak self] in self?.previous() },
            skip: { [weak self] in self?.skip() }
        )
    }

    /// Sang trang sau; đang ở trang cuối thì kết thúc onboarding.
    ///
    /// Trang có khai native toàn màn hình chèn giữa (xem
    /// ``OnboardingAdPlacement/interlude``) thì ad chen vào trước, đóng xong mới lật
    /// trang. Kho chưa có ad sẵn thì lật luôn — **không chờ nạp**, vì đây là phản hồi cho
    /// một cú bấm.
    public func next() {
        guard !isPresentingInterlude else { return }

        MonetAnalytics.log("onboard_\(currentPage + 1)_next")

        guard !isLastPage else {
            finish()
            return
        }

        let target = currentPage + 1

        guard let placement = OnboardingAdPlacement.interlude[currentPage],
              MonetAds.shared.isReady(placement: placement) else {
            currentPage = target
            return
        }

        isPresentingInterlude = true
        Task {
            _ = await MonetAds.shared.showIfReady(placement: placement)
            isPresentingInterlude = false
            currentPage = target
        }
    }

    /// Trang đã log `onboard_N_view` — mỗi trang chỉ log một lần mỗi phiên, kể cả khi
    /// view dựng lại (ad chèn giữa đóng, lùi trang rồi tiến lại).
    private var loggedPageViews: Set<Int> = []

    /// Log lượt xem trang hiện tại (`onboard_1_view`...). ``MonetOnboardingView`` gọi
    /// mỗi lần trang đổi; app tự vẽ onboarding thì gọi tay cùng chỗ với ``preloadAds()``.
    public func trackPageView() {
        guard loggedPageViews.insert(currentPage).inserted else { return }
        MonetAnalytics.log("onboard_\(currentPage + 1)_view")
    }

    /// Nạp sẵn quảng cáo cho bước kế tiếp, theo bảng ``OnboardingAdPlacement/preload``.
    ///
    /// Gọi mỗi lần vào một trang: ``next()`` chỉ hiện ad đã nằm sẵn trong kho, nên trang
    /// nào không nạp trước là trang đó không bao giờ chèn được — và native của trang sau
    /// cũng chỉ hiện ngay khi lật tới nếu đã nạp từ trang này.
    public func preloadAds() {
        for placement in OnboardingAdPlacement.preload[currentPage] ?? [] {
            MonetAds.shared.preload(placement: placement)
        }
    }

    /// Lùi một trang; đang ở trang đầu thì không làm gì.
    public func previous() {
        guard !isFirstPage else { return }
        currentPage -= 1
    }

    /// Nhảy thẳng tới một trang. Ngoài phạm vi thì bỏ qua.
    public func go(to page: Int) {
        guard page >= 0, page < config.totalPage else { return }
        currentPage = page
    }

    /// Bỏ qua phần còn lại, kết thúc onboarding ngay.
    public func skip() {
        finish()
    }

    /// Mở paywall của onboarding (nếu có khai), chèn interstitial kết thúc, rồi mới
    /// báo xong. Chỉ chạy đúng một lần — `next` ở trang cuối và `skip` cùng nổ cũng
    /// không mở được hai paywall.
    private func finish() {
        guard !didFinish else { return }
        didFinish = true

        // Nạp interstitial kết thúc ngay từ mốc này: skip từ trang nào cũng có đường
        // nạp (bảng preload theo trang chỉ nạp nó khi vào trang 2), và thời gian người
        // dùng ngắm paywall chính là thời gian nạp.
        MonetAds.shared.preload(placement: OnboardingAdPlacement.finishInterstitial)

        Task {
            // Paywall có thật sự lên màn không — không khai, bị tắt trong config, hay
            // user premium đều là `false`. `show` luôn gọi `onClose` kể cả khi bị chặn,
            // nên onboarding không bao giờ kẹt ở đây.
            var didShowPaywall = false
            if !config.paywallPlacement.isEmpty {
                await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                    didShowPaywall = PaywallManager.shared.show(config.paywallPlacement) {
                        continuation.resume()
                    }
                }
            }

            if didShowPaywall {
                // `show` trả về ngay lúc paywall *bắt đầu* đóng. Chờ animation đóng
                // chạy hết rồi mới chèn tiếp, không thì hai lớp chồng lên nhau.
                try? await Task.sleep(nanoseconds: Self.paywallDismissSettleNanoseconds)

                // Người dùng vừa ngắm paywall — từng đó thời gian đủ cho lượt preload
                // ở trên chạy xong, nên chỉ hiện ad có sẵn, không giữ họ thêm.
                _ = await MonetAds.shared.showIfReady(
                    placement: OnboardingAdPlacement.finishInterstitial
                )
            } else {
                // Paywall không lên màn thì không có khoảng ngắm nào để nạp nhờ — chờ
                // nạp theo `timeoutSeconds` của chính vị trí, hết giờ thì đi tiếp
                // (lần nạp vẫn chạy ngầm, ad về muộn nằm kho cho lần sau).
                _ = await MonetAds.shared.show(
                    placement: OnboardingAdPlacement.finishInterstitial
                )
            }

            isFinished = true
        }
    }
}
