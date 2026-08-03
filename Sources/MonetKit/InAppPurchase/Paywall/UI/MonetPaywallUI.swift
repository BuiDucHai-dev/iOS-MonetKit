//
//  MonetPaywallUI.swift
//  MonetKit
//

import SwiftUI

/// Nơi app cắm giao diện paywall của mình vào kit.
///
/// Khai **một lần** lúc launch: kit đưa sang `(type, variant)` và context, app tự
/// rẽ nhánh và trả về view tương ứng.
///
///     MonetPaywallUI.bind { type, variant, ctx in
///         switch type {
///         case .fullscreen:
///             switch variant {
///             case 2:  FullscreenPaywall02(products: ctx.products, onPurchase: ctx.purchase)
///             default: FullscreenPaywall01(products: ctx.products, onPurchase: ctx.purchase)
///             }
///         case .dialog:      DialogPaywall01(products: ctx.products, onPurchase: ctx.purchase)
///         case .bottomSheet: BottomSheetPaywall01(products: ctx.products, onPurchase: ctx.purchase)
///         }
///     }
///
/// Variant lạ từ Remote Config là việc của nhánh `default:` bên app — kit không đoán hộ.
@MainActor
public enum MonetPaywallUI {

    private static var builder: ((PaywallType, Int, PaywallViewContext) -> AnyView)?

    /// Gắn bộ giao diện của app. Gọi lại sẽ thay bộ cũ.
    public static func bind<Content: View>(
        @ViewBuilder _ builder: @escaping (_ type: PaywallType, _ variant: Int, _ context: PaywallViewContext) -> Content
    ) {
        Self.builder = { AnyView(builder($0, $1, $2)) }
    }

    /// Gỡ bộ giao diện đang gắn (dùng trong test, hoặc khi đổi bộ lúc chạy).
    public static func unbind() {
        builder = nil
    }

    /// App đã gắn giao diện chưa.
    public static var isBound: Bool { builder != nil }

    static func view(for context: PaywallViewContext) -> AnyView? {
        builder?(context.type, context.variant, context)
    }
}
