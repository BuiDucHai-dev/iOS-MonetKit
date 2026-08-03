//
//  OnboardingContainerView.swift
//  MonetKit
//

import SwiftUI

/// SwiftUI Container View mở rộng cho phép bất kỳ ứng dụng nào tự thiết kế 100% giao diện Onboarding (Custom UI),
/// nhưng vẫn kế thừa toàn bộ logic quản lý trang, điều hướng và lưu trạng thái hoàn thành của MonetKit.
public struct OnboardingContainerView<Content: View>: View {
    @StateObject private var viewModel: OnboardingViewModel
    private let content: (Int, OnboardingPage, OnboardingViewModel) -> Content

    public init(
        viewModel: OnboardingViewModel,
        @ViewBuilder content: @escaping (Int, OnboardingPage, OnboardingViewModel) -> Content
    ) {
        _viewModel = StateObject(wrappedValue: viewModel)
        self.content = content
    }

    public var body: some View {
        Group {
            if let currentPage = viewModel.currentPage {
                content(viewModel.currentPageIndex, currentPage, viewModel)
            }
        }
    }
}
