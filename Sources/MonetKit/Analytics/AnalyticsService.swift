//
//  AnalyticsService.swift
//  MonetKit
//
//  Firebase Analytics wrapper — the transport only.
//  Apps declare their own typed event enum and funnel it through `log(_:parameters:)`,
//  so Firebase naming stays out of the call sites:
//
//      enum AnalyticsEvent { case scanCompleted(format: String) ... }
//      AnalyticsService.log(event.name, parameters: event.parameters)
//

import Foundation
import FirebaseAnalytics

public enum AnalyticsService {
    /// Log an event by name with string parameters.
    public static func log(_ name: String, parameters: [String: String] = [:]) {
        Analytics.logEvent(name, parameters: parameters)
    }

    /// Log a screen view (call from `.onAppear` of a screen).
    public static func logScreen(_ name: String, class screenClass: String? = nil) {
        Analytics.logEvent(AnalyticsEventScreenView, parameters: [
            AnalyticsParameterScreenName: name,
            AnalyticsParameterScreenClass: screenClass ?? name,
        ])
    }

    /// Attach a user property to subsequent events.
    public static func setUserProperty(_ value: String?, for name: String) {
        Analytics.setUserProperty(value, forName: name)
    }
}
