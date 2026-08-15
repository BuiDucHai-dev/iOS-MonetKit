//
//  MonetOnboardingView.swift
//  MonetKit
//

import SwiftUI

/// Vỏ chạy logic onboarding: giữ trang, gọi paywall ở cuối, và gắn native ad theo trang.
///
/// Giao diện từng trang là của app; kit chỉ xếp nội dung ở trên và quảng cáo ở dưới.
/// Trang nào hiện quảng cáo nào tra trong ``OnboardingAdPlacement``.
public struct MonetOnboardingView<Content: View>: View {
    @StateObject private var viewModel: OnboardingViewModel

    private let onFinish: () -> Void
    private let content: (OnboardingContext) -> Content

    /// Tạo onboarding với cấu hình flow mặc định hoặc tuỳ chỉnh.
    @MainActor
    public init(
        config: OnboardingFlowConfig = OnboardingFlowConfig(),
        onFinish: @escaping () -> Void,
        @ViewBuilder content: @escaping (OnboardingContext) -> Content
    ) {
        self.init(
            viewModel: OnboardingViewModel(config: config),
            onFinish: onFinish,
            content: content
        )
    }

    /// Tạo onboarding với một `OnboardingViewModel` do app tự dựng (để test hoặc chia sẻ state).
    public init(
        viewModel: OnboardingViewModel,
        onFinish: @escaping () -> Void,
        @ViewBuilder content: @escaping (OnboardingContext) -> Content
    ) {
        _viewModel = StateObject(wrappedValue: viewModel)
        self.onFinish = onFinish
        self.content = content
    }

    public var body: some View {
        VStack(spacing: 0) {
            content(viewModel.context)

            if let placement = OnboardingAdPlacement.native[viewModel.currentPage] {
                MonetNativeAd(placement: placement)
            }
        }
        // Nạp sẵn native chèn giữa ngay khi vào trang: lúc người dùng bấm sang trang sau,
        // ad phải đã nằm trong kho thì mới chèn được.
        .task(id: viewModel.currentPage) {
            viewModel.trackPageView()
            viewModel.preloadAds()
        }
        .onChange(of: viewModel.isFinished) { _, finished in
            if finished { onFinish() }
        }
    }
}
