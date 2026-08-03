//
//  AnalyticsService.swift
//  MonetKit
//

import Foundation
import FirebaseAnalytics

public enum AnalyticsService {
    /// Track a custom event with optional parameters
    public static func logEvent(_ name: String, parameters: [String: Any]? = nil) {
        Analytics.logEvent(name, parameters: parameters)
    }

    /// Set user property
    public static func setUserProperty(_ value: String?, forName name: String) {
        Analytics.setUserProperty(value, forName: name)
    }

    /// Set user ID
    public static func setUserID(_ userID: String?) {
        Analytics.setUserID(userID)
    }
}
