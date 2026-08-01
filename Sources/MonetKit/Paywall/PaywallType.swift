//
//  PaywallType.swift
//  MonetKit
//
//  How a paywall is presented on screen. The rendering itself is the app's job —
//  MonetKit only carries the remote-driven *decision* of which shape to use.
//

import Foundation

public enum PaywallType: Sendable {
    case fullscreen
    case dialog
    case bottomSheet

    /// Stacking priority. A paywall can only be pushed on top of another one
    /// whose level is STRICTLY lower (fullscreen < bottomSheet < dialog).
    public var level: Int {
        switch self {
        case .fullscreen:  return 0
        case .bottomSheet: return 1
        case .dialog:      return 2
        }
    }
}

/// Dynamic key helper for flexible casing decoding (camelCase, snake_case, PascalCase)
public struct DynamicCodingKey: CodingKey {
    public var stringValue: String
    public var intValue: Int?

    public init?(stringValue: String) {
        self.stringValue = stringValue
        self.intValue = nil
    }

    public init?(intValue: Int) {
        self.stringValue = "\(intValue)"
        self.intValue = intValue
    }
}
