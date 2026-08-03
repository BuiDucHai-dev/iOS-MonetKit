//
//  AdPlacement.swift
//  MonetKit
//

import Foundation

public struct AdPlacement: Codable, Sendable, Identifiable, Hashable {
    public let id: String
    public let format: AdFormat
    /// Thứ tự ưu tiên (waterfall) của các mạng quảng cáo cho vị trí này.
    /// Ví dụ: [.appLovin, .google, .pangle]
    public var networkPriority: [AdNetwork]
    /// Mapping chứa Ad Unit ID cho từng Ad Network.
    /// Ví dụ: [.google: "ca-app-pub-xxx/yyy", .appLovin: "max_unit_123"]
    public var adUnitIDs: [AdNetwork: String]

    public init(
        id: String,
        format: AdFormat,
        networkPriority: [AdNetwork] = [],
        adUnitIDs: [AdNetwork: String] = [:]
    ) {
        self.id = id
        self.format = format
        self.networkPriority = networkPriority
        self.adUnitIDs = adUnitIDs
    }

    /// Trả về Ad Unit ID tương ứng cho một mạng cụ thể
    public func adUnitID(for network: AdNetwork) -> String? {
        return adUnitIDs[network]
    }
}
