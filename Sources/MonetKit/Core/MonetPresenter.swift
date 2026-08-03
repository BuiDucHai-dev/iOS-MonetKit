//
//  MonetPresenter.swift
//  MonetKit
//

import UIKit

/// Tìm `UIViewController` đang nằm trên cùng để trình diễn quảng cáo.
/// Cần thiết vì các SDK ads chỉ nhận presenter kiểu UIKit, kể cả khi app viết bằng SwiftUI.
public enum MonetPresenter {

    @MainActor
    public static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first

        guard let window = scene?.windows.first(where: \.isKeyWindow) ?? scene?.windows.first,
              let root = window.rootViewController else {
            return nil
        }
        return topMost(from: root)
    }

    @MainActor
    private static func topMost(from viewController: UIViewController) -> UIViewController {
        if let presented = viewController.presentedViewController {
            return topMost(from: presented)
        }
        if let nav = viewController as? UINavigationController, let visible = nav.visibleViewController {
            return topMost(from: visible)
        }
        if let tab = viewController as? UITabBarController, let selected = tab.selectedViewController {
            return topMost(from: selected)
        }
        return viewController
    }
}
