//
//  MonetOnboardingView.swift
//  MonetKit
//

import SwiftUI

/// Vỏ bọc màn Onboarding: MonetKit giữ trang đang mở và bước paywall ở cuối;
/// app tự vẽ 100% giao diện của mình.
///
/// `content` nhận `OnboardingContext`: `currentPage` / `totalPage` để vẽ nội dung
/// và page control, `next` / `previous` / `skip` để điều khiển.
/// `onFinish` được gọi đúng một lần, sau khi paywall của onboarding đã đóng — đây
/// là lúc app lưu cờ đã onboarding và chuyển màn.
///
/// Variant là chuyện của app: chọn thiết kế **trước** khi dựng view này.
///
///     MonetOnboardingView(config: .init(totalPage: 3)) {
///         appState.didCompleteOnboarding = true
///     } content: { ctx in
///         MyOnboardingPage(index: ctx.currentPage, total: ctx.totalPage)
///             .overlay(alignment: .bottom) {
///                 Button(ctx.isLastPage ? "Start" : "Next", action: ctx.next)
///             }
///     }
///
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
        content(viewModel.context)
            .onChange(of: viewModel.isFinished) { _, finished in
                if finished { onFinish() }
            }
    }
}
