//
//  PaywallManager.swift
//  MonetKit
//

import Foundation
import Observation

/// Mở paywall từ bất kỳ đâu — kể cả từ bên trong MonetKit (splash, onboarding).
///
///     PaywallManager.shared.show("onboarding") { /* đã đóng */ }
///     await PaywallManager.shared.show("onboarding")   // chờ tới lúc đóng
///
/// Manager chỉ giữ **stack các paywall đang mở**. Giao diện là của app: app đăng ký
/// view theo `(type, variant)` qua `MonetPaywallUI`, và gắn `.monetPaywallHost()`
/// một lần ở root để stack được vẽ ra.
@MainActor
@Observable
public final class PaywallManager {

    public static let shared = PaywallManager()

    init() {}

    /// Stack paywall, dưới trước. Phần tử cuối là cái đang nằm trên cùng.
    public private(set) var requests: [PaywallRequest] = []

    /// Số paywall được phép hiển thị cùng lúc (nền + một cái chồng lên).
    public var maxDepth: Int = 2

    public var isPaywallShowing: Bool { !requests.isEmpty }

    public var topRequest: PaywallRequest? { requests.last }

    // MARK: - Mở

    /// Mở paywall cho một placement, dùng cấu hình từ Remote Config.
    /// - Returns: `true` nếu đã đưa vào stack. `false` nếu bị chặn — lúc đó `onClose`
    ///   chạy ngay, để flow của nơi gọi không bao giờ đứng lại chờ.
    @discardableResult
    public func show(_ placement: String, onClose: @escaping () -> Void = {}) -> Bool {
        guard !StoreKitManager.shared.isPremium else {
            onClose()
            return false
        }

        guard !MonetAds.shared.isPresentingFullScreenAd else {
            onClose()
            return false
        }

        let catalog = IAPRemoteConfig.current
        let config = catalog.config(for: placement)   // thiếu placement thì rơi về entry "default"

        guard config.enable else {
            onClose()
            return false
        }

        let request = PaywallRequest(
            placement: placement,
            config: config,
            onClose: onClose
        )

        guard canShow(request) else {
            onClose()
            return false
        }

        append(request)
        return true
    }

    /// Dạng `async`: suspend cho tới khi paywall đóng. Đây là dạng dùng trong kit,
    /// nơi flow cần "mở paywall, chờ đóng, đi tiếp".
    public func show(_ placement: String) async {
        await withCheckedContinuation { continuation in
            show(placement) { continuation.resume() }
        }
    }

    /// Chỉ chồng lên được paywall có level thấp hơn hẳn:
    /// fullscreen → bottomSheet → dialog. Cùng level hoặc thấp hơn là chặn.
    func canShow(_ request: PaywallRequest) -> Bool {
        guard let top = requests.last else { return true }
        return requests.count < maxDepth && request.type.level > top.type.level
    }

    func append(_ request: PaywallRequest) {
        requests.append(request)
        MonetAnalytics.logPaywallShown(request)
    }

    // MARK: - Đóng

    /// Đang đóng stack vì vừa mua xong — mấy lượt dismiss đó không phải người dùng
    /// tự đóng, không log `close_iap`.
    private var isDismissingAfterPurchase = false

    /// Đóng paywall trên cùng.
    public func dismiss() {
        guard let request = requests.popLast() else { return }
        if !isDismissingAfterPurchase {
            MonetAnalytics.logPaywallClosed(request)
        }
        request.onClose()
    }

    /// Đóng cả stack, từ trên xuống.
    public func dismissAll() {
        while !requests.isEmpty { dismiss() }
    }

    /// Đóng đúng một paywall trong stack (host dùng khi không tra được view).
    public func dismiss(id: UUID) {
        guard let index = requests.firstIndex(where: { $0.id == id }) else { return }
        let request = requests.remove(at: index)
        if !isDismissingAfterPurchase {
            MonetAnalytics.logPaywallClosed(request)
        }
        request.onClose()
    }

    // MARK: - Mua hàng

    /// Mua rồi đóng cả stack nếu thành công. Thất bại thì giữ nguyên paywall để user thử lại.
    @discardableResult
    public func purchase(_ productID: String) async -> PurchaseOutcome {
        let request = topRequest
        let outcome = await StoreKitManager.shared.purchase(productID)
        if let request {
            MonetAnalytics.logPaymentResult(request: request, productID: productID, outcome: outcome)
        }
        if outcome == .success {
            isDismissingAfterPurchase = true
            dismissAll()
            isDismissingAfterPurchase = false
        }
        return outcome
    }

    /// App gọi khi người dùng chọn một gói trên paywall (event `click_subcription`).
    /// Chọn gói là state riêng trong view của app nên kit không tự thấy được.
    public func trackProductSelected(_ productID: String) {
        guard let request = topRequest else { return }
        MonetAnalytics.logProductSelected(request: request, productID: productID)
    }

    public func restore() async {
        await StoreKitManager.shared.restore()
        if StoreKitManager.shared.isPremium { dismissAll() }
    }
}
