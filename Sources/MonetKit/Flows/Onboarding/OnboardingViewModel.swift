//
//  OnboardingViewModel.swift
//  MonetKit
//

import SwiftUI

@MainActor
public final class OnboardingViewModel: ObservableObject {
    @Published public var currentPageIndex: Int = 0
    @Published public private(set) var isCompleted: Bool
    
    public let pages: [OnboardingPage]
    public let config: OnboardingFlowConfig

    public init(pages: [OnboardingPage], config: OnboardingFlowConfig = OnboardingFlowConfig()) {
        self.pages = pages
        self.config = config
        self.isCompleted = UserDefaults.standard.bool(forKey: config.completionUserDefaultsKey)
    }

    public var currentPage: OnboardingPage? {
        guard currentPageIndex >= 0 && currentPageIndex < pages.count else { return nil }
        return pages[currentPageIndex]
    }

    public var isLastPage: Bool {
        return currentPageIndex == pages.count - 1
    }

    public func nextPage() {
        if isLastPage {
            completeOnboarding()
        } else {
            currentPageIndex += 1
        }
    }

    public func previousPage() {
        if currentPageIndex > 0 {
            currentPageIndex -= 1
        }
    }

    public func skip() {
        completeOnboarding()
    }

    /// Đánh dấu hoàn tất onboarding. Nếu `config.autoPresentPaywallOnCompletion` bật,
    /// paywall được mở trước và chỉ khi nó đóng thì onboarding mới coi là xong —
    /// app không cần tự gọi paywall ở đây nữa.
    public func completeOnboarding() {
        UserDefaults.standard.set(true, forKey: config.completionUserDefaultsKey)

        guard config.autoPresentPaywallOnCompletion else {
            isCompleted = true
            return
        }

        Task {
            // `show` luôn trả về (kể cả khi bị từ chối hay không có host),
            // nên onboarding không bao giờ kẹt ở đây.
            await PaywallManager.shared.show(config.paywallPlacementID)
            isCompleted = true
        }
    }

    public func resetOnboarding() {
        UserDefaults.standard.set(false, forKey: config.completionUserDefaultsKey)
        currentPageIndex = 0
        isCompleted = false
    }
}
