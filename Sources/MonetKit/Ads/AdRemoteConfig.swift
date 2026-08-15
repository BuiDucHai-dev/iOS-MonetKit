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

    /// Bundle gộp: **một** key `ad_config` chứa nguyên nội dung file cấu hình —
    /// `{"ad_config": [...], "ad_chain_config": {...}, "ad_settings": {...}}`, cùng shape
    /// với `AdsConfig.json` nên chép nguyên file lên console là chạy.
    ///
    /// `nil` khi giá trị không phải object (ví dụ shape cũ: mảng units trần) — lúc đó
    /// ba property dưới rơi về đường đọc key rời.
    public static var currentFile: AdConfigFile? {
        RemoteConfigService.decode(AdConfigFile.self, for: MonetConfig.adConfigKey)
    }

    /// Danh mục hiện hành. Thiếu key hoặc JSON sai thì trả mảng rỗng — không vị trí nào
    /// được cấu hình, nên cũng không quảng cáo nào chạy.
    public static var current: [AdUnit] {
        if let file = currentFile { return file.units }
        return RemoteConfigService.decode([AdUnit].self, for: MonetConfig.adConfigKey) ?? []
    }

    /// Bảng kịch bản hiện hành: lấy từ bundle gộp; giá trị `ad_config` là shape cũ thì
    /// đọc key rời `ad_chain_config`. Thiếu hoặc sai thì trả bảng rỗng — màn nào cũng
    /// rơi về mặc định của nó.
    public static var currentChains: [String: AdChain] {
        if let file = currentFile { return file.chains }
        return RemoteConfigService.decode([String: AdChain].self, for: MonetConfig.adChainConfigKey) ?? [:]
    }

    /// Cấu hình chung hiện hành: lấy từ bundle gộp; shape cũ thì đọc key rời
    /// `ad_settings`. Thiếu hoặc sai thì mọi giá trị về mặc định.
    public static var currentSettings: AdSettings {
        if let file = currentFile { return file.settings }
        return RemoteConfigService.decode(AdSettings.self, for: MonetConfig.adSettingsKey) ?? AdSettings()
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
