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

    /// Remote Config key holding the ad catalog (an array of `AdUnit`).
    nonisolated(unsafe) public static var adConfigKey: String = "ad_config"

    /// Remote Config key holding the ad chains — which placements a screen tries and
    /// in what order (a dictionary of screen key to `AdChain`).
    nonisolated(unsafe) public static var adChainConfigKey: String = "ad_chain_config"

    /// Remote Config key holding the global ad settings (an `AdSettings` object).
    nonisolated(unsafe) public static var adSettingsKey: String = "ad_settings"

    /// Remote Config key acting as the global paywall kill-switch.
    /// When the key is absent from Remote Config, paywalls are treated as ENABLED —
    /// forgetting to publish the flag must never silently kill monetization.
    nonisolated(unsafe) public static var paywallEnabledKey: String = "paywall_enabled"
}
