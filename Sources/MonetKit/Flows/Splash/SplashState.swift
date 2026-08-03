//
//  SplashState.swift
//  MonetKit
//

import Foundation

public enum SplashState: Equatable, Sendable {
    case idle
    case loading
    case adReady
    case completed
    case failed(String)
}
