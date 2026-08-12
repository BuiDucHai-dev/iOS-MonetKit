//
//  AdRemoteConfig.swift
//  MonetKit
//

import Foundation

/// Danh mục vị trí quảng cáo lấy từ Firebase Remote Config (key: `MonetConfig.adConfigKey`).
///
/// Payload là một mảng `AdUnit`, khai thẳng được trên console:
///
///     [
///       { "placement": "splash_open", "format": "appOpen",      "adUnitID": "ca-app-pub-.../..." },
///       { "placement": "home_inter",  "format": "interstitial", "adUnitID": "ca-app-pub-.../..." },
///       { "placement": "home_banner", "format": "banner",       "adUnitID": "ca-app-pub-.../...", "enable": false }
///     ]
public enum AdRemoteConfig {

    /// Danh mục hiện hành. Thiếu key hoặc JSON sai thì trả mảng rỗng — không vị trí nào
    /// được cấu hình, nên cũng không quảng cáo nào chạy.
    public static var current: [AdUnit] {
        RemoteConfigService.decode([AdUnit].self, for: MonetConfig.adConfigKey) ?? []
    }

    /// Bảng kịch bản hiện hành (key `ad_chain_config`), khoá là tên màn.
    /// Thiếu key hoặc JSON sai thì trả bảng rỗng — màn nào cũng rơi về mặc định của nó.
    public static var currentChains: [String: AdChain] {
        RemoteConfigService.decode([String: AdChain].self, for: MonetConfig.adChainConfigKey) ?? [:]
    }

    /// Cấu hình chung hiện hành (key `ad_settings`).
    /// Thiếu key hoặc JSON sai thì mọi giá trị về mặc định.
    public static var currentSettings: AdSettings {
        RemoteConfigService.decode(AdSettings.self, for: MonetConfig.adSettingsKey) ?? AdSettings()
    }

    /// Nạp danh mục, bảng kịch bản và cấu hình chung từ Remote Config, đẩy thẳng vào
    /// ``MonetAds``.
    @MainActor
    @discardableResult
    public static func loadAndApply() -> [AdUnit] {
        let units = current
        MonetAds.shared.configure(units: units)
        MonetAds.shared.configure(chains: currentChains)
        MonetAds.shared.configure(settings: currentSettings)
        return units
    }

    /// JSON để đăng ký default nội bộ cho `RemoteConfigService.configure(defaults:)`,
    /// cho app có danh mục dùng tạm trước lần fetch đầu tiên.
    public static func jsonString(for units: [AdUnit]) -> String {
        guard let data = try? JSONEncoder().encode(units) else { return "[]" }
        return String(decoding: data, as: UTF8.self)
    }

    /// JSON default cho khoá `ad_chain_config`, cùng mục đích với bản trên.
    public static func jsonString(for chains: [String: AdChain]) -> String {
        guard let data = try? JSONEncoder().encode(chains) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }
}
