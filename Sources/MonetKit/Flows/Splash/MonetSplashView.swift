//
//  MonetSplashView.swift
//  MonetKit
//

import SwiftUI

/// Vỏ bọc màn Splash: MonetKit lo chuỗi khởi động (Remote Config, StoreKit,
/// preload + hiển thị App Open Ad), app tự vẽ 100% giao diện splash của mình.
///
/// `content` nhận `SplashState` để app tự vẽ giao diện chờ (thanh loading vô hạn,
/// animation logo...). MonetKit không cung cấp phần trăm tiến độ — thời gian chờ
/// phụ thuộc mạng nên mọi con số đều là bịa.
/// `onFinished` được gọi đúng một lần, khi mọi thứ đã xong (kể cả App Open Ad đã
/// đóng) — đây là lúc app gỡ splash đi.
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
            content: content,
            onFinished: onFinished,
            onRemoteConfigLoaded: onRemoteConfigLoaded
        )
    }

    /// Tạo splash với một `SplashViewModel` do app tự dựng (để test hoặc chia sẻ state).
    public init(
        viewModel: SplashViewModel,
        remoteConfigDefaults: [String: NSObject]? = nil,
        @ViewBuilder content: @escaping (SplashState) -> Content,
        onFinished: @escaping () -> Void,
        onRemoteConfigLoaded: (() -> Void)? = nil
    ) {
        _viewModel = StateObject(wrappedValue: viewModel)
        self.remoteConfigDefaults = remoteConfigDefaults
        self.content = content
        self.onFinished = onFinished
        self.onRemoteConfigLoaded = onRemoteConfigLoaded
    }

    public var body: some View {
        content(viewModel.state)
            .task {
                viewModel.startSplashSequence(defaultsRemoteConfig: remoteConfigDefaults)
            }
            .onChange(of: viewModel.state) { _, newState in
                handle(newState)
            }
            .onChange(of: viewModel.didLoadRemoteConfig) { _, loaded in
                if loaded { onRemoteConfigLoaded?() }
            }
    }

    private func handle(_ state: SplashState) {
        switch state {
        case .adReady:
            // Có App Open Ad sẵn sàng: trình diễn trước rồi mới đóng splash.
            Task { await viewModel.presentAppOpenAd() }
        case .completed:
            onFinished()
        case .idle, .loading, .failed:
            break
        }
    }
}
