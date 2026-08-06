//
//  AdRemoteConfig.swift
//  MonetKit
//

import Foundation
import MonetKit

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

    /// Nạp danh mục từ Remote Config và đẩy thẳng vào ``MonetAds``.
    @MainActor
    @discardableResult
    public static func loadAndApply() -> [AdUnit] {
        let units = current
        MonetAds.shared.configure(units: units)
        return units
    }

    /// JSON để đăng ký default nội bộ cho `RemoteConfigService.configure(defaults:)`,
    /// cho app có danh mục dùng tạm trước lần fetch đầu tiên.
    public static func jsonString(for units: [AdUnit]) -> String {
        guard let data = try? JSONEncoder().encode(units) else { return "[]" }
        return String(decoding: data, as: UTF8.self)
    }
}
