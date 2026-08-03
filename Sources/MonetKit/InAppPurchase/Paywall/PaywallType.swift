//
//  PaywallType.swift
//  MonetKit
//

import Foundation

public enum PaywallType: Sendable, Equatable, CaseIterable {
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
