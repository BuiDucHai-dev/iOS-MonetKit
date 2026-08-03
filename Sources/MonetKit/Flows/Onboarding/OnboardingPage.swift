//
//  OnboardingPage.swift
//  MonetKit
//

import Foundation

public struct OnboardingPage: Identifiable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let subtitle: String?
    public let imageName: String?
    public let systemImageName: String?
    public let adPlacementID: String?

    public init(
        id: String = UUID().uuidString,
        title: String,
        subtitle: String? = nil,
        imageName: String? = nil,
        systemImageName: String? = nil,
        adPlacementID: String? = nil
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.imageName = imageName
        self.systemImageName = systemImageName
        self.adPlacementID = adPlacementID
    }
}
