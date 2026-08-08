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

    /// Khoảng lặng để animation đóng paywall chạy hết trước khi app đổi màn.
    private static let paywallDismissSettleNanoseconds: UInt64 = 1000 * 1_000_000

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

    /// Nạp sẵn native toàn màn hình sẽ chèn khi rời trang đang mở.
    ///
    /// Gọi mỗi lần vào một trang: ``next()`` chỉ hiện ad đã nằm sẵn trong kho, nên trang
    /// nào không nạp trước là trang đó không bao giờ chèn được.
    public func preloadInterludeNative() {
        guard let placement = OnboardingAdPlacement.interlude[currentPage] else { return }
        MonetAds.shared.preload(placement: placement)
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

    /// Mở paywall của onboarding (nếu có khai) rồi mới báo xong.
    /// Chỉ chạy đúng một lần — `next` ở trang cuối và `skip` cùng nổ cũng không
    /// mở được hai paywall.
    private func finish() {
        guard !didFinish else { return }
        didFinish = true

        // Không khai paywall thì chẳng có animation nào phải chờ, xong luôn.
        guard !config.paywallPlacement.isEmpty else {
            isFinished = true
            return
        }

        Task {
            // `show` luôn trả về (kể cả khi bị chặn hay chưa gắn host), nên
            // onboarding không bao giờ kẹt ở đây.
            await PaywallManager.shared.show(config.paywallPlacement)

            // `show` trả về ngay lúc paywall *bắt đầu* đóng. Đổi màn ngay đó thì
            // animation đóng paywall và animation chuyển màn chồng lên nhau.
            try? await Task.sleep(nanoseconds: Self.paywallDismissSettleNanoseconds)

            isFinished = true
        }
    }
}
