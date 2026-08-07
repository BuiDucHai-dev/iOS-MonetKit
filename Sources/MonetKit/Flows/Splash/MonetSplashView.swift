//
//  MonetSplashView.swift
//  MonetKit
//

import SwiftUI

/// Vỏ bọc màn Splash: MonetKit lo chuỗi khởi động (Remote Config, StoreKit, paywall),
/// app tự vẽ 100% giao diện splash của mình.
///
/// `content` là giao diện chờ của app (thanh loading vô hạn, animation logo...).
/// MonetKit không cung cấp phần trăm tiến độ — thời gian chờ phụ thuộc mạng nên mọi
/// con số đều là bịa.
/// `onFinished` được gọi đúng một lần, khi mọi thứ đã xong (kể cả paywall và chuỗi
/// quảng cáo của splash đã đóng) — đây là lúc app gỡ splash đi.
/// `onRemoteConfigLoaded` được gọi sớm hơn, ngay khi Remote Config sẵn sàng đọc,
/// để app kịp dựng những thứ phụ thuộc vào nó trong lúc splash còn hiển thị.
///
///     MonetSplashView { _ in
///         MySplashUI()
///     } onFinished: {
///         appState.showSplash = false
///     } onRemoteConfigLoaded: {
///         appState.applyRemoteFlags()
///     }
///
public struct MonetSplashView<Content: View>: View {
    @StateObject private var viewModel: SplashViewModel

    private let remoteConfigDefaults: [String: NSObject]?
    private let content: (SplashState) -> Content
    private let onFinished: () -> Void
    private let onRemoteConfigLoaded: (() -> Void)?

    /// Tạo splash với cấu hình flow mặc định hoặc tuỳ chỉnh.
    @MainActor
    public init(
        config: SplashFlowConfig = SplashFlowConfig(),
        remoteConfigDefaults: [String: NSObject]? = nil,
        onRemoteConfigLoaded: (() -> Void)? = nil,
        onFinished: @escaping () -> Void,
        @ViewBuilder content: @escaping (SplashState) -> Content,
    ) {
        self.init(
            viewModel: SplashViewModel(config: config),
            remoteConfigDefaults: remoteConfigDefaults,
            onRemoteConfigLoaded: onRemoteConfigLoaded,
            onFinished: onFinished,
            content: content
        )
    }

    /// Tạo splash với một `SplashViewModel` do app tự dựng (để test hoặc chia sẻ state).
    public init(
        viewModel: SplashViewModel,
        remoteConfigDefaults: [String: NSObject]? = nil,
        onRemoteConfigLoaded: (() -> Void)? = nil,
        onFinished: @escaping () -> Void,
        @ViewBuilder content: @escaping (SplashState) -> Content,
    ) {
        _viewModel = StateObject(wrappedValue: viewModel)
        self.remoteConfigDefaults = remoteConfigDefaults
        self.content = content
        self.onFinished = onFinished
        self.onRemoteConfigLoaded = onRemoteConfigLoaded
    }

    public var body: some View {
        VStack(spacing: 0) {
            content(viewModel.state)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            splashBanner
        }
        .ignoresSafeArea()
            .task {
                // Gán trước khi chạy: chuỗi có thể xong ngay trong lời gọi bên dưới.
                viewModel.onRemoteConfigLoaded = onRemoteConfigLoaded
                viewModel.startSplashSequence(defaultsRemoteConfig: remoteConfigDefaults)
            }
            .onChange(of: viewModel.state) { _, newState in
                if newState == .completed { onFinished() }
            }
    }

    @ViewBuilder
    private var splashBanner: some View {
        if viewModel.config.didCompleteOnboarding,
           viewModel.didLoadRemoteConfig,
           let view = MonetAds.shared.bannerView(placement: SplashAdPlan.bannerPlacement) {
            view
        }
    }
}
