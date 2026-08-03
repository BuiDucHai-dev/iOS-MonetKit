//
//  AdNetwork.swift
//  MonetKit
//

import Foundation

public struct AdNetwork: RawRepresentable, Codable, Hashable, Equatable, Sendable, CustomStringConvertible {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public static let google = AdNetwork(rawValue: "google")
    public static let appLovin = AdNetwork(rawValue: "applovin")
    public static let pangle = AdNetwork(rawValue: "pangle")
    public static let meta = AdNetwork(rawValue: "meta")

    public var description: String {
        return rawValue
    }
}
