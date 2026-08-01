//
//  PaywallPlacementConfig.swift
//  MonetKit
//
//  Display configuration for one paywall placement (which UI shape, which
//  variant, and which products to sell). Decoded from the "PaywallConfig"
//  section of the `iap_config` Remote Config payload.
//
//  `ids` falls back to `MonetConfig.defaultProductIDs` whenever Remote Config
//  does not supply a list, so set that before the first decode.
//

import Foundation

public struct PaywallPlacementConfig: Codable, Equatable {
    public var enable: Bool = true
    public var type: String = "fullscreen"
    public var variant: Int = 1
    public var ids: [String] = MonetConfig.defaultProductIDs
    public var defaultSelection: Int = 0
    public var rawShowTipTextPaywall: Bool? = nil

    public var showTipTextPaywall: Bool {
        get { rawShowTipTextPaywall ?? false }
        set { rawShowTipTextPaywall = newValue }
    }

    enum CodingKeys: String, CodingKey {
        case enable
        case type
        case variant
        case ids
        case defaultSelection = "default_selection"
        case showTipTextPaywall = "show_tip_text_paywall"
    }

    public init(
        enable: Bool = true,
        type: String = "fullscreen",
        variant: Int = 1,
        ids: [String]? = nil,
        defaultSelection: Int = 0,
        showTipTextPaywall: Bool? = nil
    ) {
        self.enable = enable
        self.type = type
        self.variant = variant
        self.ids = ids ?? MonetConfig.defaultProductIDs
        self.defaultSelection = defaultSelection
        self.rawShowTipTextPaywall = showTipTextPaywall
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.enable = try container.decodeIfPresent(Bool.self, forKey: .enable) ?? true
        self.type = try container.decodeIfPresent(String.self, forKey: .type) ?? "fullscreen"
        self.variant = try container.decodeIfPresent(Int.self, forKey: .variant) ?? 1
        self.ids = try container.decodeIfPresent([String].self, forKey: .ids) ?? MonetConfig.defaultProductIDs

        if let val = try? container.decode(Int.self, forKey: .defaultSelection) {
            self.defaultSelection = val
        } else if let strVal = try? container.decode(String.self, forKey: .defaultSelection), let val = Int(strVal) {
            self.defaultSelection = val
        } else {
            self.defaultSelection = 0
        }

        let dynamicContainer = try decoder.container(keyedBy: DynamicCodingKey.self)
        if let key = DynamicCodingKey(stringValue: "show_tip_text_paywall"),
           let val = try dynamicContainer.decodeIfPresent(Bool.self, forKey: key) {
            self.rawShowTipTextPaywall = val
        } else if let key = DynamicCodingKey(stringValue: "ShowTipTextPaywall"),
                  let val = try dynamicContainer.decodeIfPresent(Bool.self, forKey: key) {
            self.rawShowTipTextPaywall = val
        } else if let key = DynamicCodingKey(stringValue: "showTipTextPaywall"),
                  let val = try dynamicContainer.decodeIfPresent(Bool.self, forKey: key) {
            self.rawShowTipTextPaywall = val
        } else {
            self.rawShowTipTextPaywall = nil
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(enable, forKey: .enable)
        try container.encode(type, forKey: .type)
        try container.encode(variant, forKey: .variant)
        try container.encode(ids, forKey: .ids)
        try container.encode(defaultSelection, forKey: .defaultSelection)
        try container.encodeIfPresent(rawShowTipTextPaywall, forKey: .showTipTextPaywall)
    }

    public var paywallType: PaywallType {
        switch type.lowercased() {
        case "dialog":                      return .dialog
        case "bottomsheet", "bottom_sheet": return .bottomSheet
        default:                            return .fullscreen
        }
    }
}
