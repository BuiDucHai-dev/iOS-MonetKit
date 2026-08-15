//
//  OnboardingPaywallFollowUp.swift
//  MonetKit
//

import Foundation

/// Hai paywall mời tiếp của luồng onboarding, chồng thẳng lên paywall onboarding.
///
/// Kit không biết tên placement của app nên nhận qua đây; app khai một lần lúc dựng
/// (`PaywallManager.shared.onboardingFollowUp = ...`). Không khai thì `dismiss()` và
/// `purchase()` chạy đúng như mặc định, không có bước mời tiếp nào.
///
/// Luồng đầy đủ:
///
/// - Mua **hỏng** trên paywall onboarding → chồng ``purchaseFailed`` lên trên.
///   Đóng nó thì quay lại đúng paywall onboarding, chưa kết thúc onboarding.
/// - Bấm đóng paywall onboarding → chồng ``closed`` lên trên **thay vì** đóng luôn.
///   Đóng ``closed`` mới đóng nốt paywall onboarding bên dưới, onboarding mới chạy
///   tiếp sang bước quảng cáo kết thúc.
public struct OnboardingPaywallFollowUp: Sendable, Equatable {

    /// Placement của paywall onboarding — cái nằm dưới, làm nền cho hai cái kia.
    public var base: String

    /// Mời tiếp khi người dùng **đóng** paywall onboarding.
    public var closed: String

    /// Mời tiếp khi lượt mua trên paywall onboarding **không thành công**.
    public var purchaseFailed: String

    /// Khoá `UserDefaults` của cờ "đã mời tiếp một lần".
    ///
    /// Cờ dùng **chung** cho cả hai: trong một máy, onboarding chỉ mời thêm đúng một
    /// lần — mua hỏng đã mời rồi thì lúc đóng không mời nữa, và ngược lại.
    public var onceFlagKey: String

    public init(base: String, closed: String, purchaseFailed: String, onceFlagKey: String) {
        self.base = base
        self.closed = closed
        self.purchaseFailed = purchaseFailed
        self.onceFlagKey = onceFlagKey
    }
}
