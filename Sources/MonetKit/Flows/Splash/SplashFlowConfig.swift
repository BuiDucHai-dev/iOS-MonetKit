//
//  SplashFlowConfig.swift
//  MonetKit
//

import Foundation

public struct SplashFlowConfig: Sendable {
    
    public var timeoutMilliseconds: Int
    public var paywallPlacement: String = ""
    public var didCompleteOnboarding: Bool = true

    public init(
        timeoutMilliseconds: Int = 6000,
        paywallPlacement: String = "splash",
        didCompleteOnboarding: Bool = true
    ) {
        self.timeoutMilliseconds = timeoutMilliseconds
        self.paywallPlacement = paywallPlacement
        self.didCompleteOnboarding = didCompleteOnboarding
    }
}
