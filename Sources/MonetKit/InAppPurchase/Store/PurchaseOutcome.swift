//
//  PurchaseOutcome.swift
//  MonetKit
//

import Foundation

/// Result of a purchase attempt, simplified for UI consumption.
public enum PurchaseOutcome: Equatable, Sendable {
    case success
    case cancelled
    case pending    // e.g. Ask to Buy — completes later via Transaction.updates
    case failed
}
