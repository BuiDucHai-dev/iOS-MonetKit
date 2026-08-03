//
//  SplashViewModel.swift
//  MonetKit
//

import Foundation
import Combine

/// Main ViewModel chịu trách nhiệm quản lý toàn bộ vòng đời và logic khởi chạy màn Splash.
/// Đã được đóng gói hoàn toàn tách biệt khỏi giao diện (UI Decoupled).
@MainActor
public final class SplashViewModel: ObservableObject {
    @Published public private(set) var state: SplashState = .idle

    @Published public private(set) var didLoadRemoteConfig = false

    public let config: SplashFlowConfig

    private var didProceed = false

    /// Khoảng lặng để animation đóng paywall chạy hết trước khi app đổi màn.
    private static let paywallDismissSettleNanoseconds: UInt64 = 500 * 1_000_000

    public init(config: SplashFlowConfig = SplashFlowConfig()) {
        self.config = config
    }

    public func startSplashSequence(defaultsRemoteConfig: [String: NSObject]? = nil) {
        guard state == .idle else { return }

        state = .loading

        let timeoutTask = Task { [config] in
            let nanoseconds = UInt64(max(0, config.timeoutMilliseconds)) * 1_000_000
            try? await Task.sleep(nanoseconds: nanoseconds)
            guard !Task.isCancelled else { return }
            await self.proceedAfterRemoteConfig()
        }

        Task {
            await RemoteConfigService.configure(defaults: defaultsRemoteConfig ?? [:])
            didLoadRemoteConfig = true
            timeoutTask.cancel()
            await proceedAfterRemoteConfig()
        }
    }
    
    private func proceedAfterRemoteConfig() async {
        guard !didProceed else { return }
        didProceed = true
        
        Task {
            await StoreKitManager.shared.configure(ids: IAPRemoteConfig.current.allIDs)
        }

        // Chưa qua onboarding: đóng splash luôn, không paywall nên cũng không có
        // animation nào phải chờ.
        guard config.didCompleteOnboarding else {
            self.state = .completed
            return
        }

        if !config.paywallPlacement.isEmpty {
            await PaywallManager.shared.show(config.paywallPlacement)
        }
        try? await Task.sleep(nanoseconds: Self.paywallDismissSettleNanoseconds)

        self.state = .completed
    }
}
