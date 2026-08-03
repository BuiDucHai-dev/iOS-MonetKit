//
//  PaywallViewContext.swift
//  MonetKit
//

import Foundation
import StoreKit

/// Mọi thứ view paywall của app cần, gói lại một chỗ.
///
/// Kit lo dữ liệu (sản phẩm nào, chọn sẵn cái nào) và hành vi (mua, đóng, restore);
/// app chỉ còn việc vẽ.
@MainActor
public struct PaywallViewContext {
    public let request: PaywallRequest

    /// Mua sản phẩm rồi tự đóng stack nếu thành công.
    /// Truyền `nil` thì dùng `defaultProductID`.
    public let purchase: (String?) -> Void

    /// Đóng paywall này.
    public let dismiss: () -> Void

    /// Khôi phục giao dịch cũ.
    public let restore: () -> Void

    /// Đang có một lần mua chạy dở — view nên khoá tương tác.
    public let isPurchasing: Bool

    public var placement: String { request.placement }
    public var type: PaywallType { request.type }
    public var variant: Int { request.variant }
    public var productIDs: [String] { request.productIDs }
    public var defaultSelection: Int { request.defaultSelection }
    public var showTipTextPaywall: Bool { request.showTipTextPaywall }
    public var defaultProductID: String? { request.defaultProductID }

    /// Sản phẩm đã có giá, theo đúng thứ tự hiển thị.
    /// **`nil` khi chưa đủ** — view vẽ skeleton. Giá tự về vì `StoreKitManager`
    /// là `@Observable`.
    public var products: [Product]? {
        let loaded = productIDs.compactMap { StoreKitManager.shared.product(for: $0) }
        return loaded.count == productIDs.count ? loaded : nil
    }
}
