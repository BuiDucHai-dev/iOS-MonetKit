//
//  Product+Extensions.swift
//  MonetKit
//
//  Helper extensions for StoreKit.Product:
//  checking free trial, calculating trial days, discount offers, subscription period types,
//  and weekly price breakdown formatting.
//
//  Note: `String(localized:)` resolves against the main bundle, so the strings
//  below come from the *consuming app's* localization tables.
//

import Foundation
import StoreKit

public extension Product {
    /// Subscription Period Unit Types
    enum PeriodType: String, Equatable {
        case day
        case week
        case month
        case year
        case nonSubscription
    }

    /// The type of subscription period (day, week, month, year, or nonSubscription)
    var periodType: PeriodType {
        guard let unit = subscription?.subscriptionPeriod.unit else {
            return .nonSubscription
        }
        switch unit {
        case .day:   return .day
        case .week:  return .week
        case .month: return .month
        case .year:  return .year
        @unknown default: return .day
        }
    }

    /// Display title for the subscription period (e.g., "Weekly", "Monthly", "Yearly")
    var periodTitle: String {
        switch periodType {
        case .day:
            let value = subscription?.subscriptionPeriod.value ?? 1
            return value == 1 ? String(localized: "daily", defaultValue: "Daily") : "\(value) Days"
        case .week:
            let value = subscription?.subscriptionPeriod.value ?? 1
            return value == 1 ? String(localized: "weekly", defaultValue: "Weekly") : "\(value) Weeks"
        case .month:
            let value = subscription?.subscriptionPeriod.value ?? 1
            return value == 1 ? String(localized: "monthly", defaultValue: "Monthly") : "\(value) Months"
        case .year:
            let value = subscription?.subscriptionPeriod.value ?? 1
            return value == 1 ? String(localized: "yearly", defaultValue: "Yearly") : "\(value) Years"
        case .nonSubscription:
            return displayName
        }
    }

    /// Price per period string (e.g. "đ499.000/year", "đ99.000/week")
    var pricePerPeriod: String {
        switch periodType {
        case .week:  return "\(displayPrice)/week"
        case .month: return "\(displayPrice)/month"
        case .year:  return "\(displayPrice)/year"
        default:     return displayPrice
        }
    }

    /// Calculates weekly breakdown price string formatted in product currency (e.g. "đ9.596/week" or "$0.96/week")
    var weeklyBreakdownPrice: String {
        guard let unit = subscription?.subscriptionPeriod.unit else {
            return displayPrice
        }
        let weeklyDecimal: Decimal
        switch unit {
        case .week:
            let value = subscription?.subscriptionPeriod.value ?? 1
            weeklyDecimal = price / Decimal(value)
        case .month:
            let value = subscription?.subscriptionPeriod.value ?? 1
            weeklyDecimal = price / Decimal(value * 4)
        case .year:
            let value = subscription?.subscriptionPeriod.value ?? 1
            weeklyDecimal = price / Decimal(value * 52)
        case .day:
            let value = subscription?.subscriptionPeriod.value ?? 1
            weeklyDecimal = price * Decimal(7) / Decimal(value)
        @unknown default:
            weeklyDecimal = price
        }

        let formattedWeekly = weeklyDecimal.formatted(priceFormatStyle)
        return "\(formattedWeekly)/week"
    }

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

    /// Formatted free trial title (e.g., "3-Day" or "7-Day")
    var freeTrialTitle: String? {
        if let days = freeTrialDays {
            return "\(days)-Day"
        }
        return nil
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
