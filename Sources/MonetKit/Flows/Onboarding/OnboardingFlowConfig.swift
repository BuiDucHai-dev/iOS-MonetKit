//
//  OnboardingFlowConfig.swift
//  MonetKit
//

import Foundation

public struct OnboardingFlowConfig: Sendable {
    /// Cho phép hiển thị nút Skip để bỏ qua Onboarding
    public var allowSkip: Bool
    
    /// Tự mở paywall `paywallPlacementID` khi onboarding xong, và chỉ coi là hoàn tất
    /// sau khi paywall đóng. Mặc định **tắt**: app nào đang tự gọi paywall ở cuối
    /// onboarding mà bật cái này sẽ mở hai lần.
    public var autoPresentPaywallOnCompletion: Bool

    /// Placement ID của Paywall (ví dụ: "onboarding_paywall")
    public var paywallPlacementID: String
    
    /// Key trong UserDefaults lưu trạng thái hoàn thành Onboarding
    public var completionUserDefaultsKey: String

    public init(
        allowSkip: Bool = true,
        autoPresentPaywallOnCompletion: Bool = false,
        paywallPlacementID: String = "onboarding",
        completionUserDefaultsKey: String = "has_completed_onboarding"
    ) {
        self.allowSkip = allowSkip
        self.autoPresentPaywallOnCompletion = autoPresentPaywallOnCompletion
        self.paywallPlacementID = paywallPlacementID
        self.completionUserDefaultsKey = completionUserDefaultsKey
    }
}
