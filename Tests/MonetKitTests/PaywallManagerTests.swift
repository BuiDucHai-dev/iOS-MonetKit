//
//  PaywallManagerTests.swift
//  MonetKitTests
//

import XCTest
@testable import MonetKit

@MainActor
final class PaywallManagerTests: XCTestCase {

    private var manager: PaywallManager!

    override func setUp() async throws {
        try await super.setUp()
        manager = PaywallManager()
    }

    /// `show(_:)` đọc Remote Config nên không chạy được trong test nếu chưa có Firebase.
    /// Dựng thẳng request rồi đẩy qua `canShow` — đúng phần logic cần kiểm.
    private func request(
        _ placement: String,
        type: String = "fullscreen",
        ids: [String] = ["week", "year"],
        defaultSelection: Int = 0,
        onClose: @escaping () -> Void = {}
    ) -> PaywallRequest {
        PaywallRequest(
            placement: placement,
            config: PaywallPlacementConfig(type: type, ids: ids, defaultSelection: defaultSelection),
            onClose: onClose
        )
    }

    @discardableResult
    private func push(_ request: PaywallRequest) -> Bool {
        guard manager.canShow(request) else {
            request.onClose()
            return false
        }
        manager.append(request)
        return true
    }

    // MARK: - Stack

    func testHigherLevelMayStackOnLower() {
        push(request("onboarding", type: "fullscreen"))
        XCTAssertTrue(push(request("upsell", type: "dialog")))

        XCTAssertEqual(manager.requests.count, 2)
        XCTAssertEqual(manager.topRequest?.placement, "upsell")
    }

    func testSameLevelIsRefused() {
        push(request("onboarding", type: "fullscreen"))
        XCTAssertFalse(push(request("another", type: "fullscreen")))

        XCTAssertEqual(manager.requests.count, 1)
    }

    func testLowerLevelIsRefused() {
        push(request("dialog_one", type: "dialog"))
        XCTAssertFalse(push(request("sheet", type: "bottomsheet")))

        XCTAssertEqual(manager.requests.count, 1)
    }

    func testMaxDepthIsRespected() {
        manager.maxDepth = 2
        push(request("base", type: "fullscreen"))
        push(request("mid", type: "bottomsheet"))
        XCTAssertFalse(push(request("top", type: "dialog")))

        XCTAssertEqual(manager.requests.count, 2)
    }

    // MARK: - onClose

    func testDismissFiresOnCloseOnce() {
        var closed = 0
        push(request("onboarding", onClose: { closed += 1 }))

        manager.dismiss()
        manager.dismiss()   // stack đã rỗng

        XCTAssertEqual(closed, 1)
        XCTAssertFalse(manager.isPaywallShowing)
    }

    func testRefusedRequestStillFiresOnClose() {
        // Flow của nơi gọi phải chạy tiếp kể cả khi paywall không mở được.
        push(request("onboarding", type: "fullscreen"))

        var closed = 0
        XCTAssertFalse(push(request("another", type: "fullscreen", onClose: { closed += 1 })))
        XCTAssertEqual(closed, 1)
    }

    func testDismissAllClosesTopDown() {
        var closed: [String] = []
        push(request("base", type: "fullscreen", onClose: { closed.append("base") }))
        push(request("top", type: "dialog", onClose: { closed.append("top") }))

        manager.dismissAll()

        XCTAssertEqual(closed, ["top", "base"])
        XCTAssertTrue(manager.requests.isEmpty)
    }

    func testDismissByIDRemovesThatRequestOnly() {
        var closed: [String] = []
        let base = request("base", type: "fullscreen", onClose: { closed.append("base") })
        push(base)
        push(request("top", type: "dialog", onClose: { closed.append("top") }))

        manager.dismiss(id: base.id)

        XCTAssertEqual(closed, ["base"])
        XCTAssertEqual(manager.requests.map(\.placement), ["top"])
    }

    // MARK: - Cấu hình placement

    func testDefaultSelectionOutOfBoundsClampsToZero() {
        let r = request("home", ids: ["week", "year"], defaultSelection: 7)

        XCTAssertEqual(r.defaultSelection, 0)
        XCTAssertEqual(r.defaultProductID, "week")
    }

    func testDefaultSelectionIsKeptWhenValid() {
        let r = request("home", ids: ["week", "year"], defaultSelection: 1)

        XCTAssertEqual(r.defaultProductID, "year")
    }

    func testNoProductsMeansNoDefaultID() {
        let r = request("home", ids: [])

        XCTAssertNil(r.defaultProductID)
    }
}
