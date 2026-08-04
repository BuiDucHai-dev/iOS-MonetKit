//
//  OnboardingFlowConfig.swift
//  MonetKit
//

import Foundation

/// Onboarding chạy: lật trang trong phạm vi `totalPage` → paywall (nếu có khai)
/// → báo xong. Giao diện từng trang là của app.
///
/// Trang đang mở không khai ở đây — kit luôn bắt đầu từ trang 0 rồi trả số trang
/// hiện tại ngược lên cho view qua `OnboardingContext`.
public struct OnboardingFlowConfig: Sendable {
    /// Tổng số trang.
    public var totalPage: Int

    /// Placement paywall mở khi onboarding xong, trước khi gọi `onFinish`.
    /// Chuỗi rỗng = không mở paywall.
    public var paywallPlacement: String

    public init(
        totalPage: Int = 1,
        paywallPlacement: String = "onboarding"
    ) {
        self.totalPage = totalPage
        self.paywallPlacement = paywallPlacement
    }
}
