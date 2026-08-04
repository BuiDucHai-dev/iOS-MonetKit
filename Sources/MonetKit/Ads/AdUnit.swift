//
//  AdUnit.swift
//  MonetKit
//

import Foundation

/// Một vị trí quảng cáo trong app, gắn với đúng một AdMob ad unit.
///
/// `placement` là khoá nghiệp vụ mà app gọi tới (`"home_inter"`, `"splash_open"`) —
/// cùng cách đặt tên với placement của paywall. `adUnitID` là id thật bên AdMob.
///
/// JSON tương ứng, khai được thẳng trên Firebase Remote Config:
///
///     {
///       "placement": "home_inter",
///       "format": "interstitial",
///       "adUnitID": "ca-app-pub-3940256099942544/1033173712",
///       "enable": true
///     }
public struct AdUnit: Codable, Sendable, Identifiable, Hashable {

    public var id: String { placement }

    public let placement: String
    public let format: MonetAdFormat
    public let adUnitID: String

    /// Tắt riêng một vị trí mà không cần gỡ khỏi payload. Thiếu field này thì coi như bật.
    public var enable: Bool

    public init(
        placement: String,
        format: MonetAdFormat,
        adUnitID: String,
        enable: Bool = true
    ) {
        self.placement = placement
        self.format = format
        self.adUnitID = adUnitID
        self.enable = enable
    }

    enum CodingKeys: String, CodingKey {
        case placement, format, adUnitID, enable
    }

    /// Decode rộng tay: thiếu `enable` thì mặc định bật, giống cách `IAPRemoteConfig` xử lý.
    /// Sai `format` hoặc thiếu `adUnitID` thì mới ném — vì lúc đó entry vô nghĩa.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.placement = try container.decode(String.self, forKey: .placement)
        self.format = try container.decode(MonetAdFormat.self, forKey: .format)
        self.adUnitID = try container.decode(String.self, forKey: .adUnitID)
        self.enable = try container.decodeIfPresent(Bool.self, forKey: .enable) ?? true
    }

    /// Vị trí dùng được: đang bật và có ad unit id.
    public var isUsable: Bool {
        enable && !adUnitID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
