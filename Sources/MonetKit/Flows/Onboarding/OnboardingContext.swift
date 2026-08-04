//
//  OnboardingContext.swift
//  MonetKit
//

import Foundation

/// Mọi thứ view onboarding của app cần, gói lại một chỗ.
///
/// Kit lo dữ liệu (trang mấy trên mấy) và hành vi (lật trang, bỏ qua);
/// app chỉ còn việc vẽ.
@MainActor
public struct OnboardingContext {
    /// Trang đang hiển thị, 0-based.
    public let currentPage: Int

    /// Tổng số trang, lấy từ `OnboardingFlowConfig`.
    public let totalPage: Int

    /// Sang trang sau. Đang ở trang cuối thì kết thúc onboarding.
    public let next: () -> Void

    /// Lùi một trang. Đang ở trang đầu thì không làm gì.
    public let previous: () -> Void

    /// Bỏ qua phần còn lại, kết thúc onboarding ngay.
    public let skip: () -> Void

    public var isFirstPage: Bool { currentPage <= 0 }
    public var isLastPage: Bool { currentPage >= totalPage - 1 }

    /// Kit tự dựng context khi chạy thật. Init này để app dựng tay trong
    /// `#Preview` hoặc test view.
    public init(
        currentPage: Int,
        totalPage: Int,
        next: @escaping () -> Void = {},
        previous: @escaping () -> Void = {},
        skip: @escaping () -> Void = {}
    ) {
        self.currentPage = currentPage
        self.totalPage = totalPage
        self.next = next
        self.previous = previous
        self.skip = skip
    }
}
