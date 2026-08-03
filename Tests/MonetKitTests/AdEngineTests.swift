//
//  AdEngineTests.swift
//  MonetKitTests
//

import XCTest
@testable import MonetKit

final class MockAdProvider: AdProvider, @unchecked Sendable {
    let network: AdNetwork
    var shouldFailLoad: Bool
    var isReady: Bool = false
    var loadedPlacementIDs: [String] = []

    init(network: AdNetwork, shouldFailLoad: Bool = false) {
        self.network = network
        self.shouldFailLoad = shouldFailLoad
    }

    func initialize() async -> Bool {
        return true
    }

    func loadAd(placement: AdPlacement, adUnitID: String) async -> Bool {
        if shouldFailLoad {
            return false
        }
        isReady = true
        loadedPlacementIDs.append(placement.id)
        return true
    }

    func isAdReady(placement: AdPlacement) -> Bool {
        return isReady
    }

    @MainActor
    func showAd(placement: AdPlacement, from viewController: UIViewController) async -> Bool {
        isReady = false
        return true
    }
}

final class AdEngineTests: XCTestCase {

    @MainActor
    func testWaterfallPrioritySuccessOnFirstNetwork() async {
        let engine = AdEngine.shared
        let googleProvider = MockAdProvider(network: .google, shouldFailLoad: false)
        let appLovinProvider = MockAdProvider(network: .appLovin, shouldFailLoad: false)

        engine.register(provider: googleProvider)
        engine.register(provider: appLovinProvider)

        let placement = AdPlacement(
            id: "test_banner",
            format: .banner,
            networkPriority: [.google, .appLovin],
            adUnitIDs: [.google: "g_unit_123", .appLovin: "al_unit_456"]
        )

        engine.configure(placements: [placement])

        let success = await engine.loadAd(for: "test_banner")
        XCTAssertTrue(success)
        XCTAssertTrue(googleProvider.loadedPlacementIDs.contains("test_banner"))
        XCTAssertFalse(appLovinProvider.loadedPlacementIDs.contains("test_banner"))
    }

    @MainActor
    func testWaterfallPriorityFallbackToSecondNetwork() async {
        let engine = AdEngine.shared
        // Google fails, AppLovin succeeds
        let googleProvider = MockAdProvider(network: .google, shouldFailLoad: true)
        let appLovinProvider = MockAdProvider(network: .appLovin, shouldFailLoad: false)

        engine.register(provider: googleProvider)
        engine.register(provider: appLovinProvider)

        let placement = AdPlacement(
            id: "test_interstitial",
            format: .interstitial,
            networkPriority: [.google, .appLovin],
            adUnitIDs: [.google: "g_unit_123", .appLovin: "al_unit_456"]
        )

        engine.configure(placements: [placement])

        let success = await engine.loadAd(for: "test_interstitial")
        XCTAssertTrue(success)
        XCTAssertFalse(googleProvider.isAdReady(placement: placement))
        XCTAssertTrue(appLovinProvider.isAdReady(placement: placement))
        XCTAssertTrue(appLovinProvider.loadedPlacementIDs.contains("test_interstitial"))
    }
}
