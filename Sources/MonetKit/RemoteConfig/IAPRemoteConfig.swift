//
//  IAPRemoteConfig.swift
//  MonetKit
//
//  Remote-driven IAP catalog & paywall configuration (Remote Config key `iap_config`).
//  Contains "AllProduct" (product IDs to load) and "PaywallConfig" (per-placement configs).
//
//  JSON shape on the Firebase console:
//      {
//        "AllProduct": ["com.example.app.week", "com.example.app.year"],
//        "PaywallConfig": {
//          "onboarding": {
//            "enable": true,
//            "type": "fullscreen",
//            "variant": 1,
//            "ids": ["com.example.app.week", "com.example.app.year"],
//            "default_selection": 0
//          },
//          "default": { "enable": true, "type": "fullscreen", "variant": 1, "default_selection": 0 }
//        },
//        "ShowTipTextPaywall": false
//      }
//
//  Placements are plain strings here so each app can keep its own placement enum:
//
//      extension IAPRemoteConfig {
//          func config(for placement: PaywallPlacement) -> PaywallPlacementConfig {
//              config(for: placement.rawValue)
//          }
//      }
//

import Foundation

/// IAP & paywall configuration loaded from Firebase Remote Config (key: `iap_config`).
public struct IAPRemoteConfig: Codable, Equatable {

    /// Product IDs from the "AllProduct" key.
    public var allProduct: [String] = MonetConfig.defaultProductIDs

    /// Per-placement paywall configuration from the "PaywallConfig" key.
    public var paywallConfig: [String: PaywallPlacementConfig] = [:]

    /// Show the hint/tip text on the paywall ("ShowTipTextPaywall" key).
    public var showTipTextPaywall: Bool = false

    enum CodingKeys: String, CodingKey {
        case allProduct = "AllProduct"
        case paywallConfig = "PaywallConfig"
        case showTipTextPaywall = "ShowTipTextPaywall"
    }

    public init(
        allProduct: [String]? = nil,
        paywallConfig: [String: PaywallPlacementConfig] = [:],
        showTipTextPaywall: Bool = false
    ) {
        self.allProduct = allProduct ?? MonetConfig.defaultProductIDs
        self.paywallConfig = paywallConfig
        self.showTipTextPaywall = showTipTextPaywall
    }

    /// Lenient decoding — every field falls back rather than throwing.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.allProduct = try container.decodeIfPresent([String].self, forKey: .allProduct) ?? MonetConfig.defaultProductIDs
        self.paywallConfig = try container.decodeIfPresent([String: PaywallPlacementConfig].self, forKey: .paywallConfig) ?? [:]

        let dynamicContainer = try decoder.container(keyedBy: DynamicCodingKey.self)
        if let key = DynamicCodingKey(stringValue: "ShowTipTextPaywall"),
           let val = try dynamicContainer.decodeIfPresent(Bool.self, forKey: key) {
            self.showTipTextPaywall = val
        } else if let key = DynamicCodingKey(stringValue: "show_tip_text_paywall"),
                  let val = try dynamicContainer.decodeIfPresent(Bool.self, forKey: key) {
            self.showTipTextPaywall = val
        } else if let key = DynamicCodingKey(stringValue: "showTipTextPaywall"),
                  let val = try dynamicContainer.decodeIfPresent(Bool.self, forKey: key) {
            self.showTipTextPaywall = val
        } else {
            self.showTipTextPaywall = false
        }
    }

    /// Local fallback used when offline or before the first fetch completes.
    public static var fallback: IAPRemoteConfig { IAPRemoteConfig() }

    /// Currently active configuration from Remote Config.
    public static var current: IAPRemoteConfig {
        RemoteConfigService.decode(IAPRemoteConfig.self, for: MonetConfig.iapConfigKey) ?? .fallback
    }

    /// Compiled-in product IDs merged with the remote list, de-duplicated,
    /// compiled-in ones first.
    public var allIDs: [String] {
        var seen = Set<String>()
        return (MonetConfig.defaultProductIDs + allProduct).filter { seen.insert($0).inserted }
    }

    /// Configuration for one placement, falling back to the "default" placement
    /// and finally to a stock `PaywallPlacementConfig`.
    public func config(for placement: String) -> PaywallPlacementConfig {
        var baseConfig: PaywallPlacementConfig
        if let config = paywallConfig[placement] {
            baseConfig = config
        } else if let defaultConfig = paywallConfig[MonetConfig.defaultPlacementKey] {
            baseConfig = defaultConfig
        } else {
            baseConfig = PaywallPlacementConfig()
        }

        if baseConfig.rawShowTipTextPaywall == nil {
            baseConfig.showTipTextPaywall = self.showTipTextPaywall
        }
        return baseConfig
    }

    /// JSON string used to register the local default for `RemoteConfigService`.
    public var jsonString: String {
        guard let data = try? JSONEncoder().encode(self) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }
}
