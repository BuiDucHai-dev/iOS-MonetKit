//
//  MonetConfig.swift
//  MonetKit
//
//  Per-app configuration for the monetization layer.
//  Set this ONCE at launch, BEFORE calling `RemoteConfigService.configure()`
//  or `StoreKitManager.shared.configure()` — remote-config defaults are built
//  from these values.
//
//      MonetConfig.defaultProductIDs = StoreProducts.all
//

import Foundation

public enum MonetConfig {
    /// Product ids compiled into the app. Used as the fallback whenever Remote
    /// Config has not (yet) supplied a list — e.g. offline or before first fetch.
    nonisolated(unsafe) public static var defaultProductIDs: [String] = []

    /// `UserDefaults` key caching the user's premium entitlement (Bool).
    /// Kept configurable so an app can keep its existing key and not lose state.
    nonisolated(unsafe) public static var entitlementKey: String = "is_purchased"

    /// Remote Config key holding the IAP catalog & paywall payload.
    nonisolated(unsafe) public static var iapConfigKey: String = "iap_config"

    /// Placement name used when a specific placement has no entry in `PaywallConfig`.
    nonisolated(unsafe) public static var defaultPlacementKey: String = "default"
}
