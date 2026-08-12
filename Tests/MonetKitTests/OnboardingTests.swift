//
//  OnboardingTests.swift
//  MonetKitTests
//

import XCTest
import Combine
@testable import MonetKit

final class OnboardingTests: XCTestCase {

    /// `paywallPlacement` rỗng để `finish()` không phải đi qua `PaywallManager` —
    /// nhánh đó vẫn async (chèn interstitial kết thúc) nên kiểm tra bằng
    /// ``waitUntilFinished(_:)``, không assert `isFinished` ngay được.
    @MainActor
    private func makeViewModel(totalPage: Int = 3) -> OnboardingViewModel {
        OnboardingViewModel(
            config: OnboardingFlowConfig(totalPage: totalPage, paywallPlacement: "")
        )
    }

    /// Chờ `isFinished` bật lên. `finish()` chạy qua một `Task` (mở paywall, chèn
    /// interstitial) nên cờ này không bao giờ bật ngay trong cùng một turn.
    ///
    /// Trong môi trường test không có placement nào được khai, chuỗi ad kết thúc trả
    /// về ngay — timeout 2s là quá rộng rãi.
    @MainActor
    private func waitUntilFinished(
        _ viewModel: OnboardingViewModel,
        timeout: TimeInterval = 2,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let finished = expectation(description: "onboarding finished")
        let cancellable = viewModel.$isFinished
            .filter { $0 }
            .first()
            .sink { _ in finished.fulfill() }
        defer { cancellable.cancel() }

        wait(for: [finished], timeout: timeout)
        XCTAssertTrue(viewModel.isFinished, file: file, line: line)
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
        waitUntilFinished(viewModel)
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
        waitUntilFinished(viewModel)
    }

    @MainActor
    func testSinglePageFlowFinishesOnFirstNext() {
        let viewModel = makeViewModel(totalPage: 1)

        XCTAssertTrue(viewModel.isFirstPage)
        XCTAssertTrue(viewModel.isLastPage)

        viewModel.next()
        waitUntilFinished(viewModel)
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
