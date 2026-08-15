//
//  AdConfigSource.swift
//  MonetKit
//

import Foundation

/// Cấu hình quảng cáo đọc từ đâu.
///
/// Cả ba nguồn đều đọc ra cùng một thứ: danh mục ``AdUnit`` và bảng ``AdChain``. Đổi
/// nguồn không đụng tới chỗ nào khác trong app.
public enum AdConfigSource: Sendable, Equatable {

    /// `AdsConfig.json` ship kèm kit — chỉ dành cho lúc dựng và thử luồng, **không**
    /// còn là mặc định.
    ///
    /// Sửa thẳng `Sources/MonetKit/Ads/Resources/AdsConfig.json` rồi bấm chạy là thấy —
    /// không publish, không đợi fetch.
    case kitFile

    /// Một file JSON trong bundle của **app**, cho app muốn giữ cấu hình của riêng nó
    /// mà không sửa vào kit.
    ///
    /// - Parameter name: tên file, không kèm đuôi `.json`.
    case appFile(name: String)

    /// Firebase Remote Config — hai key `ad_config` và `ad_chain_config`.
    /// Đây là **mặc định** và là nguồn cho bản phát hành: đổi cấu hình không cần
    /// build lại.
    case remoteConfig
}

/// Nội dung một file cấu hình quảng cáo: danh mục vị trí và bảng kịch bản.
///
/// Dùng đúng hai khoá `ad_config` và `ad_chain_config` của Remote Config nên chép qua
/// lại không phải đổi gì:
///
///     {
///       "ad_config": [
///         { "placement": "ads_splash", "format": "appOpen", "adUnitIDs": ["ca-app-pub-.../..."] }
///       ],
///       "ad_chain_config": {
///         "splash": { "order": ["ads_splash", "ads_splash_inter"], "banner": "splash_ban" }
///       }
///     }
///
/// Khoá lạ trong file bị bỏ qua.
public struct AdConfigFile: Decodable, Sendable {

    public let units: [AdUnit]

    /// Kịch bản theo màn, khoá là tên màn (`"splash"`, `"resume"`...).
    public let chains: [String: AdChain]

    /// Cấu hình chung của tầng quảng cáo (key `ad_settings`). Thiếu thì toàn mặc định.
    public let settings: AdSettings

    /// Tên file mặc định ship kèm kit.
    public static let defaultName = "AdsConfig"

    enum CodingKeys: String, CodingKey {
        case units = "ad_config"
        case chains = "ad_chain_config"
        case settings = "ad_settings"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.units = try container.decodeIfPresent([AdUnit].self, forKey: .units) ?? []
        self.chains = try container.decodeIfPresent([String: AdChain].self, forKey: .chains) ?? [:]
        self.settings = try container.decodeIfPresent(AdSettings.self, forKey: .settings) ?? AdSettings()
    }

    /// Đọc file từ bundle. Thiếu file hoặc JSON sai thì trả `nil` và in lý do —
    /// im lặng nuốt lỗi ở đây sẽ thành "quảng cáo không chạy mà không hiểu tại sao".
    public static func load(name: String, bundle: Bundle) -> AdConfigFile? {
        guard let url = bundle.url(forResource: name, withExtension: "json") else {
            print("[MonetAds] Không tìm thấy \(name).json trong \(bundle.bundlePath).")
            return nil
        }
        do {
            let data = try Data(contentsOf: url)
            return try JSONDecoder().decode(AdConfigFile.self, from: data)
        } catch {
            print("[MonetAds] \(name).json đọc không được: \(error)")
            return nil
        }
    }

    /// Đọc file mặc định ship kèm kit.
    public static func loadFromKit() -> AdConfigFile? {
        load(name: defaultName, bundle: .module)
    }

    /// Nội dung thô của file kit, cho app đăng ký làm default của key `ad_config`
    /// (bundle gộp) trước lần fetch Remote Config đầu tiên.
    public static func kitRawJSONString() -> String? {
        guard
            let url = Bundle.module.url(forResource: defaultName, withExtension: "json"),
            let data = try? Data(contentsOf: url)
        else { return nil }
        return String(decoding: data, as: UTF8.self)
    }
}
