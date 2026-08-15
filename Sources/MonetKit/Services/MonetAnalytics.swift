//
//  MonetAnalytics.swift
//  MonetKit
//
//  Bộ event analytics chuẩn theo spec tracking của MKT, bắn qua Firebase Analytics.
//
//  Kit tự log ở đúng chỗ sự kiện xảy ra (StoreKitManager, PaywallManager, các ad
//  manager, splash/onboarding) — app không phải gọi tay, trừ hai chỗ kit không nhìn
//  thấy: `home_view` (màn chính là của app) và `click_subcription` (chọn gói là state
//  riêng trong view paywall của app, gọi qua `PaywallManager.trackProductSelected`).
//
//  Quy ước tham số của funnel IAP:
//  - `placement`   — placement của paywall (khoá trong `iap_config`).
//  - `screen_code` — biến thể giao diện, `variant` 1 → "IAP01".
//  - `funnel_type` — giá gói đang bán (displayPrice), theo quyết định của MKT.
//  - `product_id`  — id sản phẩm StoreKit.
//
//  Event phẳng cho A/B test (`view_iap_*`, `pur_success_*`) sinh cơ học từ placement:
//  bỏ tiền tố "iap_" nếu có rồi ghép đuôi — "iap_ob" → view_iap_ob / pur_success_ob.
//

import Foundation

public enum MonetAnalytics {

    /// Tắt để chặn toàn bộ event của kit (ví dụ lúc chạy UI test).
    public static var isEnabled = true

    static func log(_ name: String, _ parameters: [String: Any]? = nil) {
        guard isEnabled else { return }
        AnalyticsService.logEvent(name, parameters: parameters)
    }

    // MARK: - Funnel IAP

    /// `variant` 1 → "IAP01" — khớp định dạng screen_code trong spec.
    static func screenCode(variant: Int) -> String {
        String(format: "IAP%02d", variant)
    }

    /// Đuôi event phẳng: bỏ tiền tố "iap_" của placement nếu có.
    static func placementSuffix(_ placement: String) -> String {
        placement.hasPrefix("iap_") ? String(placement.dropFirst(4)) : placement
    }

    /// Bộ tham số chung của funnel IAP. `productID` nil thì lấy gói chọn sẵn
    /// của paywall; giá chỉ có khi sản phẩm đã nạp về `StoreKitManager`.
    @MainActor
    static func iapParameters(request: PaywallRequest, productID: String?) -> [String: Any] {
        var parameters: [String: Any] = [
            "placement": request.placement,
            "screen_code": screenCode(variant: request.variant),
        ]
        if let id = productID ?? request.defaultProductID {
            parameters["product_id"] = id
            if let product = StoreKitManager.shared.product(for: id) {
                parameters["funnel_type"] = product.displayPrice
            }
        }
        return parameters
    }

    /// Paywall vừa lên màn: `show_iap` + event phẳng `view_iap_<placement>`.
    @MainActor
    static func logPaywallShown(_ request: PaywallRequest) {
        var parameters = iapParameters(request: request, productID: nil)
        parameters.removeValue(forKey: "product_id")
        log("show_iap", parameters)
        log("view_iap_\(placementSuffix(request.placement))")
    }

    /// Người dùng đóng paywall (không phải đóng tự động sau khi mua xong).
    @MainActor
    static func logPaywallClosed(_ request: PaywallRequest) {
        log("close_iap", iapParameters(request: request, productID: nil))
    }

    /// Người dùng bấm nút mua trên paywall.
    @MainActor
    static func logCTAClicked(request: PaywallRequest, productID: String) {
        log("click_CTA", iapParameters(request: request, productID: productID))
    }

    /// Người dùng chọn một gói trên paywall. Tên event giữ nguyên chính tả của spec.
    @MainActor
    static func logProductSelected(request: PaywallRequest, productID: String) {
        log("click_subcription", iapParameters(request: request, productID: productID))
    }

    /// Kết quả một lần thanh toán từ paywall. `.pending` (Ask to Buy) không log —
    /// chưa phải thành công cũng chưa phải thất bại.
    @MainActor
    static func logPaymentResult(request: PaywallRequest, productID: String, outcome: PurchaseOutcome) {
        guard outcome != .pending else { return }

        var parameters = iapParameters(request: request, productID: productID)
        parameters["subscription_status"] = outcome == .success ? "Success" : "Fail"
        // Thành công thì lấy sự thật từ transaction (mua lại thì hết suất trial);
        // thất bại thì chưa có transaction, đành lấy theo offer của gói.
        parameters["is_freetrial"] = outcome == .success
            ? StoreKitManager.shared.lastPurchaseUsedTrial
            : StoreKitManager.shared.product(for: productID)?.hasFreeTrial ?? false
        if outcome != .success {
            parameters["reason_fail"] = StoreKitManager.shared.lastPurchaseFailureReason ?? "Unknown"
        }
        log("payment_result_iap", parameters)

        if outcome == .success {
            log("pur_success_\(placementSuffix(request.placement))")
        }
    }

    // MARK: - Quảng cáo

    /// Tên format theo spec: `appOpen` → "app_open", còn lại giữ rawValue.
    static func formatName(_ format: MonetAdFormat) -> String {
        format == .appOpen ? "app_open" : format.rawValue
    }

    /// Ad hiện thành công (impression từ SDK).
    static func logAdImpression(format: MonetAdFormat, placement: String, source: String?) {
        log("show_ads_iaa", [
            "ad_format": formatName(format),
            "ad_position": placement,
            "ad_source": source ?? "admob",
        ])
    }

    /// Người dùng bấm vào ad.
    static func logAdClick(format: MonetAdFormat, placement: String, source: String?) {
        log("click_ads_iaa", [
            "ad_format": formatName(format),
            "ad_position": placement,
            "ad_source": source ?? "admob",
        ])
    }
}
