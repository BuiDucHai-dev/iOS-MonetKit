//
//  AdUnit.swift
//  MonetKit
//

import Foundation

/// Một vị trí quảng cáo trong app, gắn với một hoặc nhiều AdMob ad unit.
///
/// `placement` là khoá nghiệp vụ mà app gọi tới (`"home_inter"`, `"splash_open"`) —
/// cùng cách đặt tên với placement của paywall. `adUnitIDs` là danh sách id thật bên
/// AdMob, thử **lần lượt từ đầu tới cuối**, có một cái load được là dừng. Nhờ vậy khai
/// được thác nước eCPM cao → thấp mà app không phải biết gì.
///
/// JSON tương ứng, khai được thẳng trên Firebase Remote Config:
///
///     {
///       "placement": "home_inter",
///       "format": "interstitial",
///       "adUnitIDs": ["ca-app-pub-.../cao", "ca-app-pub-.../thap"],
///       "enable": true,
///       "timeoutSeconds": 8,
///       "refreshSeconds": 45
///     }
///
/// Dạng một id cũng khai được, giữ nguyên field `adUnitID` cũ:
///
///     { "placement": "home_inter", "format": "interstitial", "adUnitID": "ca-app-pub-.../x" }
public struct AdUnit: Codable, Sendable, Identifiable, Hashable {

    public var id: String { placement }

    public let placement: String
    public let format: MonetAdFormat

    /// Thác nước ad unit id. Thử theo đúng thứ tự khai, dừng ở id đầu tiên load được.
    public let adUnitIDs: [String]

    /// Tắt riêng một vị trí mà không cần gỡ khỏi payload. Thiếu field này thì coi như bật.
    public var enable: Bool

    /// Trần thời gian chờ nạp cho quảng cáo toàn màn hình (appOpen/interstitial/rewarded).
    /// Hết giờ mà chưa có ad thì bỏ qua lần show đó, không bắt người dùng ngồi đợi.
    /// `nil` là dùng ``AdUnit/defaultTimeoutSeconds``.
    public var timeoutSeconds: TimeInterval?

    /// Chu kỳ tự nạp lại cho banner/native, tính từ lúc nạp xong lần trước.
    /// `nil` hoặc `<= 0` là không tự nạp lại.
    public var refreshSeconds: TimeInterval?

    /// Một request của AdMob có thể kéo tới ~60s; 10s là mức chờ mà người dùng còn
    /// chịu được ở màn splash hay giữa hai bước thao tác.
    public static let defaultTimeoutSeconds: TimeInterval = 10

    public init(
        placement: String,
        format: MonetAdFormat,
        adUnitIDs: [String],
        enable: Bool = true,
        timeoutSeconds: TimeInterval? = nil,
        refreshSeconds: TimeInterval? = nil
    ) {
        self.placement = placement
        self.format = format
        self.adUnitIDs = adUnitIDs
        self.enable = enable
        self.timeoutSeconds = timeoutSeconds
        self.refreshSeconds = refreshSeconds
    }

    /// Tiện cho vị trí chỉ có một ad unit.
    public init(
        placement: String,
        format: MonetAdFormat,
        adUnitID: String,
        enable: Bool = true,
        timeoutSeconds: TimeInterval? = nil,
        refreshSeconds: TimeInterval? = nil
    ) {
        self.init(
            placement: placement,
            format: format,
            adUnitIDs: [adUnitID],
            enable: enable,
            timeoutSeconds: timeoutSeconds,
            refreshSeconds: refreshSeconds
        )
    }

    enum CodingKeys: String, CodingKey {
        case placement, format, adUnitID, adUnitIDs, enable, timeoutSeconds, refreshSeconds
    }

    /// Decode rộng tay: thiếu `enable` thì mặc định bật, thiếu timeout/refresh thì dùng
    /// mặc định của kit, và nhận cả `adUnitID` (một id) lẫn `adUnitIDs` (thác nước) —
    /// payload cũ đang nằm trên console vẫn chạy y nguyên sau khi kit lên bản này.
    ///
    /// Sai `format` hoặc không có id nào thì mới ném, vì lúc đó entry vô nghĩa.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.placement = try container.decode(String.self, forKey: .placement)
        self.format = try container.decode(MonetAdFormat.self, forKey: .format)
        self.enable = try container.decodeIfPresent(Bool.self, forKey: .enable) ?? true
        self.timeoutSeconds = try container.decodeIfPresent(TimeInterval.self, forKey: .timeoutSeconds)
        self.refreshSeconds = try container.decodeIfPresent(TimeInterval.self, forKey: .refreshSeconds)

        if let list = try container.decodeIfPresent([String].self, forKey: .adUnitIDs) {
            self.adUnitIDs = list
        } else if let single = try container.decodeIfPresent(String.self, forKey: .adUnitID) {
            self.adUnitIDs = [single]
        } else {
            throw DecodingError.keyNotFound(
                CodingKeys.adUnitIDs,
                DecodingError.Context(
                    codingPath: container.codingPath,
                    debugDescription: "Cần `adUnitIDs` (mảng) hoặc `adUnitID` (chuỗi)."
                )
            )
        }
    }

    /// Luôn encode dạng mảng — nơi đọc lại nhận cả hai dạng nên không mất tương thích.
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(placement, forKey: .placement)
        try container.encode(format, forKey: .format)
        try container.encode(adUnitIDs, forKey: .adUnitIDs)
        try container.encode(enable, forKey: .enable)
        try container.encodeIfPresent(timeoutSeconds, forKey: .timeoutSeconds)
        try container.encodeIfPresent(refreshSeconds, forKey: .refreshSeconds)
    }

    /// Các id thật sự dùng được, đã bỏ khoảng trắng thừa và entry rỗng.
    public var usableAdUnitIDs: [String] {
        adUnitIDs
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// Vị trí dùng được: đang bật và còn ít nhất một ad unit id.
    public var isUsable: Bool {
        enable && !usableAdUnitIDs.isEmpty
    }

    /// Trần thời gian chờ nạp, đã quy về giá trị dùng được.
    public var resolvedTimeout: TimeInterval {
        guard let timeoutSeconds, timeoutSeconds > 0 else { return Self.defaultTimeoutSeconds }
        return timeoutSeconds
    }

    /// Chu kỳ tự nạp lại, `nil` nếu không bật.
    public var resolvedRefresh: TimeInterval? {
        guard let refreshSeconds, refreshSeconds > 0 else { return nil }
        return refreshSeconds
    }
}
