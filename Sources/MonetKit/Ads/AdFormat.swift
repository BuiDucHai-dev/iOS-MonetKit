//
//  AdFormat.swift
//  MonetKit
//

import Foundation

public enum AdFormat: String, Codable, Sendable, CaseIterable {
    case appOpen
    case banner
    case interstitial
    case rewarded
    case native
}
