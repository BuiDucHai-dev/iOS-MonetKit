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

    public init(config: SplashFlowConfig = SplashFlowConfig()) {
        self.config = config
    }

    /// Gọi đúng một lần, ngay khi Remote Config đọc được và danh mục quảng cáo đã áp.
    ///
    /// Gọi thẳng từ đây chứ không qua `onChange` của SwiftUI: `state` và
    /// ``didLoadRemoteConfig`` thường đổi trong cùng một nhịp cập nhật, mà `onChange` của
    /// `state` chạy trước và làm app gỡ luôn màn splash — `onChange` còn lại không bao
    /// giờ tới lượt. Callback nằm ở view model thì không phụ thuộc thứ tự đó.
    public var onRemoteConfigLoaded: (() -> Void)?

    public func startSplashSequence(defaultsRemoteConfig: [String: NSObject]? = nil) {
        guard state == .idle else { return }

        MonetAnalytics.log("splash_view")
        state = .loading

        let timeoutTask = Task { [config] in
            let nanoseconds = UInt64(max(0, config.timeoutMilliseconds)) * 1_000_000
            try? await Task.sleep(nanoseconds: nanoseconds)
            guard !Task.isCancelled else { return }
            await self.proceedAfterRemoteConfig()
        }

        Task {
            await RemoteConfigService.configure(defaults: defaultsRemoteConfig ?? [:])
            timeoutTask.cancel()

            // Áp cấu hình **trước** khi bật cờ: banner của splash chờ cờ này, bật sớm
            // một nhịp là nó hỏi danh mục lúc còn rỗng.
            applyRemoteAdConfig()
            didLoadRemoteConfig = true
            onRemoteConfigLoaded?()

            await proceedAfterRemoteConfig()
        }
    }

    /// Nạp danh mục vị trí quảng cáo từ nguồn đang dùng, **lấy được gì thì lấy nấy**.
    ///
    /// Không chốt một lần: hai đường (hết giờ / fetch xong) đều gọi, và đường nào tới
    /// trước cũng chỉ nạp đúng những gì Remote Config đang có lúc đó. Chưa có thì
    /// ``MonetAds/configure(units:)`` nhận danh sách rỗng — nó **gộp** chứ không thay
    /// nên không xoá mất gì; lượt gọi sau, khi cấu hình thật đã về, mới thực sự điền vào.
    ///
    /// Đây là chỗ trước kia làm mất quảng cáo cả phiên đầu tiên: lần cài đầu, fetch phải
    /// đăng ký Installations ID trước nên hay quá `timeoutMilliseconds`, đường hết giờ
    /// nạp trúng lúc còn rỗng rồi chốt luôn, cấu hình thật về sau không ai nạp nữa.
    private func applyRemoteAdConfig() {
        MonetAds.shared.reloadConfig()
    }

    private func proceedAfterRemoteConfig() async {
        guard !didProceed else { return }
        didProceed = true

        // Đường timeout tới đây mà chưa qua nhánh trên: vẫn phải áp cấu hình, dù lúc này
        // nhiều khả năng chỉ có default.
        applyRemoteAdConfig()

        Task {
            await StoreKitManager.shared.configure(ids: IAPRemoteConfig.current.allIDs)
        }

        // Chờ SDK quảng cáo khởi động xong — trong đó có hộp thoại ATT. Đặt ở đây để
        // người dùng trả lời ATT ngay trên nền splash, trước khi thấy onboarding, và để
        // chuỗi quảng cáo splash ngay dưới không bắn request lúc chưa biết có IDFA hay
        // không. App gọi `start()` sớm hơn ở launch cũng không sao: mọi lượt gọi cùng
        // chờ đúng một lượt khởi động.
        await MonetAds.shared.start()

        // Chưa qua onboarding: đóng splash luôn, không paywall nên cũng không có
        // animation nào phải chờ.
        guard config.didCompleteOnboarding else {
            self.state = .completed
            return
        }

        await showAds()

        self.state = .completed
    }
    
    private var ads: MonetAds? {
        let ads = MonetAds.shared
        guard SplashAdPlan.order.contains(where: { ads.unit(for: $0) != nil }) else { return nil }
        return ads
    }

    private func showAds() async {
        guard config.didCompleteOnboarding, let ads else { return }

        // Log đúng thời điểm ad phủ màn hình — `show` chỉ trả về khi ad đã đóng,
        // log sau nó là trễ cả quãng người dùng xem ad.
        ads.onNextFullScreenPresent = { MonetAnalytics.log("splash_ad_full_view") }
        defer { ads.onNextFullScreenPresent = nil }

        for placement in SplashAdPlan.order {
            if await ads.show(placement: placement) {
                await delay(SplashAdPlan.afterAdDelaySeconds)
                return
            }
        }

        await delay(SplashAdPlan.noAdDelaySeconds)
    }

    /// Giữ splash lại một nhịp. `seconds <= 0` là không chờ gì.
    private func delay(_ seconds: TimeInterval) async {
        guard seconds > 0 else { return }
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }
}
