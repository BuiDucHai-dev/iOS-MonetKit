//
//  OnboardingTests.swift
//  MonetKitTests
//

import XCTest
@testable import MonetKit

final class OnboardingTests: XCTestCase {

    @MainActor
    func testOnboardingNavigationAndCompletion() {
        let pages = [
            OnboardingPage(id: "1", title: "Welcome"),
            OnboardingPage(id: "2", title: "Features"),
            OnboardingPage(id: "3", title: "Get Started")
        ]

        let config = OnboardingFlowConfig(completionUserDefaultsKey: "test_onboarding_key")
        let viewModel = OnboardingViewModel(pages: pages, config: config)
        viewModel.resetOnboarding()

        XCTAssertEqual(viewModel.currentPageIndex, 0)
        XCTAssertEqual(viewModel.currentPage?.title, "Welcome")
        XCTAssertFalse(viewModel.isLastPage)

        viewModel.nextPage()
        XCTAssertEqual(viewModel.currentPageIndex, 1)
        XCTAssertEqual(viewModel.currentPage?.title, "Features")

        viewModel.nextPage()
        XCTAssertEqual(viewModel.currentPageIndex, 2)
        XCTAssertTrue(viewModel.isLastPage)

        viewModel.nextPage()
        XCTAssertTrue(viewModel.isCompleted)
    }
}
