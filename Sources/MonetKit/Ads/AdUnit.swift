//
//  AdUnit.swift
//  MonetKit
//

import Foundation

public struct AdUnit: Codable, Sendable, Identifiable, Hashable {

    public var id: String { placement }

    public let placement: String
    
    public let format: MonetAdFormat

    public let adUnitIDs: [String]

    public var enable: Bool

    public var timeoutSeconds: TimeInterval?

    public var refreshSeconds: TimeInterval?

    public var nativeStyle: NativeAdStyle?

    public static let defaultTimeoutSeconds: TimeInterval = 10

    public init(
        placement: String,
        format: MonetAdFormat,
        adUnitIDs: [String],
        enable: Bool = true,
        timeoutSeconds: TimeInterval? = nil,
        refreshSeconds: TimeInterval? = nil,
        nativeStyle: NativeAdStyle? = nil
    ) {
        self.placement = placement
        self.format = format
        self.adUnitIDs = adUnitIDs
        self.enable = enable
        self.timeoutSeconds = timeoutSeconds
        self.refreshSeconds = refreshSeconds
        self.nativeStyle = nativeStyle
    }

    public init(
        placement: String,
        format: MonetAdFormat,
        adUnitID: String,
        enable: Bool = true,
        timeoutSeconds: TimeInterval? = nil,
        refreshSeconds: TimeInterval? = nil,
        nativeStyle: NativeAdStyle? = nil
    ) {
        self.init(
            placement: placement,
            format: format,
            adUnitIDs: [adUnitID],
            enable: enable,
            timeoutSeconds: timeoutSeconds,
            refreshSeconds: refreshSeconds,
            nativeStyle: nativeStyle
        )
    }

    enum CodingKeys: String, CodingKey {
        case placement, format, adUnitID, adUnitIDs, enable, timeoutSeconds, refreshSeconds
        case nativeStyle
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.placement = try container.decode(String.self, forKey: .placement)
        self.format = try container.decode(MonetAdFormat.self, forKey: .format)
        self.enable = try container.decodeIfPresent(Bool.self, forKey: .enable) ?? true
        self.timeoutSeconds = try container.decodeIfPresent(TimeInterval.self, forKey: .timeoutSeconds)
        self.refreshSeconds = try container.decodeIfPresent(TimeInterval.self, forKey: .refreshSeconds)

        let aliases = try decoder.container(keyedBy: DynamicCodingKey.self)
        self.nativeStyle = try container.decodeIfPresent(NativeAdStyle.self, forKey: .nativeStyle)
            ?? NativeAdStyle(remote: aliases.decodeIfPresentString("style"))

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

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(placement, forKey: .placement)
        try container.encode(format, forKey: .format)
        try container.encode(adUnitIDs, forKey: .adUnitIDs)
        try container.encode(enable, forKey: .enable)
        try container.encodeIfPresent(timeoutSeconds, forKey: .timeoutSeconds)
        try container.encodeIfPresent(refreshSeconds, forKey: .refreshSeconds)
        try container.encodeIfPresent(nativeStyle, forKey: .nativeStyle)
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

    /// Dáng native đã quy về giá trị dùng được.
    public var resolvedNativeStyle: NativeAdStyle { nativeStyle ?? .size190 }
}
