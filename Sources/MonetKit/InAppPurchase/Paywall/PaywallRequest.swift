//
//  PaywallRequest.swift
//  MonetKit
//

import Foundation

/// Một paywall đang nằm trong stack: cấu hình của placement đã được giải ra sẵn,
/// cộng callback báo cho nơi gọi biết lúc nó đóng.
///
/// Định danh là `UUID` chứ không phải placement, vì cùng một placement có thể được
/// mở lại lần nữa và `ForEach` không được coi hai lần đó là một.
public struct PaywallRequest: Identifiable {
    public let id = UUID()

    public let placement: String
    public let type: PaywallType
    public let variant: Int
    public let productIDs: [String]
    public let defaultSelection: Int
    public let showTipTextPaywall: Bool

    let onClose: () -> Void

    init(placement: String, config: PaywallPlacementConfig, onClose: @escaping () -> Void) {
        self.placement = placement
        self.type = config.paywallType
        self.variant = config.variant
        self.productIDs = config.ids
        self.defaultSelection = productIDs.indices.contains(config.defaultSelection) ? config.defaultSelection : 0
        self.showTipTextPaywall = config.showTipTextPaywall
        self.onClose = onClose
    }

    /// Id được chọn sẵn, `nil` khi chưa có gì để bán.
    public var defaultProductID: String? {
        guard productIDs.indices.contains(defaultSelection) else { return nil }
        return productIDs[defaultSelection]
    }
}
