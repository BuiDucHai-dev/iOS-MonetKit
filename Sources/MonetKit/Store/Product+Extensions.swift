//
//  Product+Extensions.swift
//  MonetKit
//
//  Helper extensions for StoreKit.Product:
//  checking free trial, calculating trial days, discount offers, and intro period labels.
//

import Foundation
import StoreKit

public extension Product {
    /// Checks if the product has an active Free Trial introductory offer
    var hasFreeTrial: Bool {
        guard let intro = subscription?.introductoryOffer else { return false }
        return intro.paymentMode == .freeTrial
    }

    /// Calculates the number of days in the free trial period (if available)
    var freeTrialDays: Int? {
        guard let intro = subscription?.introductoryOffer,
              intro.paymentMode == .freeTrial else {
            return nil
        }
        let period = intro.period
        switch period.unit {
        case .day:
            return period.value
        case .week:
            return period.value * 7
        case .month:
            return period.value * 30
        case .year:
            return period.value * 365
        @unknown default:
            return period.value
        }
    }

    /// Checks if the product has an introductory discount offer (PayAsYouGo or PayUpFront)
    var hasDiscount: Bool {
        guard let intro = subscription?.introductoryOffer else { return false }
        return intro.paymentMode == .payAsYouGo || intro.paymentMode == .payUpFront
    }

    /// Localized price string for introductory discount (if available)
    var discountDisplayPrice: String? {
        guard hasDiscount, let intro = subscription?.introductoryOffer else { return nil }
        return intro.displayPrice
    }

    /// Human-readable label for the introductory offer period (e.g. "week", "month", "year")
    var introPeriodLabel: String {
        guard let intro = subscription?.introductoryOffer else { return "week" }
        switch intro.period.unit {
        case .day:   return intro.period.value == 1 ? "day" : "\(intro.period.value) days"
        case .week:  return intro.period.value == 1 ? "week" : "\(intro.period.value) weeks"
        case .month: return intro.period.value == 1 ? "month" : "\(intro.period.value) months"
        case .year:  return intro.period.value == 1 ? "year" : "\(intro.period.value) years"
        @unknown default: return "period"
        }
    }
}
