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
    public func next() {
        guard !isLastPage else {
            finish()
            return
        }
        currentPage += 1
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
