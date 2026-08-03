//
//  MonetOnboardingView.swift
//  MonetKit
//

import SwiftUI

/// Màn hình Onboarding mẫu dựng sẵn (Built-in Template) của MonetKit.
/// Hỗ trợ swipe giữa các trang, Page Control (dấu chấm), nút Continue / Start và nút Skip.
public struct MonetOnboardingView<MainContent: View>: View {
    @StateObject private var viewModel: OnboardingViewModel
    private let accentColor: Color
    private let mainContent: () -> MainContent

    public init(
        viewModel: OnboardingViewModel,
        accentColor: Color = .blue,
        @ViewBuilder mainContent: @escaping () -> MainContent
    ) {
        _viewModel = StateObject(wrappedValue: viewModel)
        self.accentColor = accentColor
        self.mainContent = mainContent
    }

    public var body: some View {
        Group {
            if viewModel.isCompleted {
                mainContent()
            } else {
                VStack(spacing: 0) {
                    // Header / Skip Button
                    HStack {
                        Spacer()
                        if viewModel.config.allowSkip && !viewModel.isLastPage {
                            Button("Skip") {
                                viewModel.skip()
                            }
                            .foregroundColor(.secondary)
                            .padding()
                        }
                    }
                    .frame(height: 44)

                    // Page Carousel
                    TabView(selection: $viewModel.currentPageIndex) {
                        ForEach(0..<viewModel.pages.count, id: \.self) { index in
                            let page = viewModel.pages[index]
                            VStack(spacing: 24) {
                                Spacer()

                                if let imageName = page.imageName, !imageName.isEmpty {
                                    Image(imageName)
                                        .resizable()
                                        .scaledToFit()
                                        .frame(maxHeight: 250)
                                } else if let sysName = page.systemImageName {
                                    Image(systemName: sysName)
                                        .resizable()
                                        .scaledToFit()
                                        .frame(width: 100, height: 100)
                                        .foregroundColor(accentColor)
                                }

                                VStack(spacing: 12) {
                                    Text(page.title)
                                        .font(.system(size: 26, weight: .bold, design: .rounded))
                                        .multilineTextAlignment(.center)

                                    if let subtitle = page.subtitle {
                                        Text(subtitle)
                                            .font(.body)
                                            .foregroundColor(.secondary)
                                            .multilineTextAlignment(.center)
                                            .padding(.horizontal, 32)
                                    }
                                }

                                Spacer()
                            }
                            .tag(index)
                        }
                    }
                    .tabViewStyle(PageTabViewStyle(indexDisplayMode: .always))

                    // Bottom Navigation Button
                    Button(action: {
                        viewModel.nextPage()
                    }) {
                        Text(viewModel.isLastPage ? "Get Started" : "Continue")
                            .font(.headline)
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .background(accentColor)
                            .cornerRadius(14)
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 24)
                }
            }
        }
    }
}
