//
//  OnboardingTests.swift
//  MonetKitTests
//

import XCTest
@testable import MonetKit

final class OnboardingTests: XCTestCase {

    /// `paywallPlacement` rỗng để `finish()` chốt xong ngay trong cùng một turn —
    /// có placement thì nó phải đi qua `PaywallManager` và một `Task`.
    @MainActor
    private func makeViewModel(totalPage: Int = 3) -> OnboardingViewModel {
        OnboardingViewModel(
            config: OnboardingFlowConfig(totalPage: totalPage, paywallPlacement: "")
        )
    }

    @MainActor
    func testNextAdvancesThenFinishesOnLastPage() {
        let viewModel = makeViewModel()

        XCTAssertEqual(viewModel.currentPage, 0)
        XCTAssertTrue(viewModel.isFirstPage)
        XCTAssertFalse(viewModel.isLastPage)

        viewModel.next()
        XCTAssertEqual(viewModel.currentPage, 1)
        XCTAssertFalse(viewModel.isFirstPage)
        XCTAssertFalse(viewModel.isLastPage)

        viewModel.next()
        XCTAssertEqual(viewModel.currentPage, 2)
        XCTAssertTrue(viewModel.isLastPage)
        XCTAssertFalse(viewModel.isFinished)

        viewModel.next()
        XCTAssertTrue(viewModel.isFinished)
        XCTAssertEqual(viewModel.currentPage, 2, "Trang cuối không được nhảy quá phạm vi")
    }

    @MainActor
    func testPreviousStopsAtFirstPage() {
        let viewModel = makeViewModel()
        viewModel.next()
        XCTAssertEqual(viewModel.currentPage, 1)

        viewModel.previous()
        XCTAssertEqual(viewModel.currentPage, 0)

        viewModel.previous()
        XCTAssertEqual(viewModel.currentPage, 0)
        XCTAssertFalse(viewModel.isFinished, "Lùi khỏi trang đầu không được kết thúc onboarding")
    }

    @MainActor
    func testSkipFinishesFromAnyPage() {
        let viewModel = makeViewModel()

        viewModel.skip()
        XCTAssertTrue(viewModel.isFinished)
    }

    @MainActor
    func testSinglePageFlowFinishesOnFirstNext() {
        let viewModel = makeViewModel(totalPage: 1)

        XCTAssertTrue(viewModel.isFirstPage)
        XCTAssertTrue(viewModel.isLastPage)

        viewModel.next()
        XCTAssertTrue(viewModel.isFinished)
        XCTAssertEqual(viewModel.currentPage, 0)
    }

    @MainActor
    func testGoToIgnoresOutOfRangePages() {
        let viewModel = makeViewModel()

        viewModel.go(to: 2)
        XCTAssertEqual(viewModel.currentPage, 2)

        viewModel.go(to: 3)
        viewModel.go(to: -1)
        XCTAssertEqual(viewModel.currentPage, 2)
    }

    @MainActor
    func testContextMirrorsViewModelAndDrivesIt() {
        let viewModel = makeViewModel()

        var context = viewModel.context
        XCTAssertEqual(context.currentPage, 0)
        XCTAssertEqual(context.totalPage, 3)
        XCTAssertTrue(context.isFirstPage)

        context.next()
        context = viewModel.context
        XCTAssertEqual(context.currentPage, 1)
        XCTAssertFalse(context.isFirstPage)
    }
}
