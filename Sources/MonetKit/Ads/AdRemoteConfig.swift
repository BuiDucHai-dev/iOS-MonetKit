//
//  AdRemoteConfig.swift
//  MonetKit
//

import Foundation

public struct AdRemoteConfig {
    /// Remote Config key mặc định chứa danh sách cấu hình Ad Placements
    public static var defaultAdConfigKey: String = "ad_placements_config"

    /// Tải cấu hình Placements từ Remote Config và cập nhật trực tiếp vào AdEngine
    /// - Parameter key: Remote Config key (mặc định là "ad_placements_config")
    @MainActor
    @discardableResult
    public static func loadAndApply(forKey key: String = defaultAdConfigKey) -> [AdPlacement] {
        guard let placements = RemoteConfigService.decode([AdPlacement].self, for: key) else {
            print("[AdRemoteConfig] Không thể decode AdPlacement từ Remote Config key '\(key)'")
            return []
        }
        
        AdEngine.shared.configure(placements: placements)
        print("[AdRemoteConfig] Đã cập nhật thành công \(placements.count) placements từ Remote Config.")
        return placements
    }
}
