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

    /// Hai paywall mời tiếp của luồng onboarding. `nil` là tắt hẳn bước mời tiếp.
    public var onboardingFollowUp: OnboardingPaywallFollowUp?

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
    ///
    /// Ngoại lệ: hai paywall mời tiếp của onboarding được chồng thẳng lên paywall
    /// onboarding bất kể level — chúng là bước nối của cùng một luồng, không phải một
    /// lớp mời chen ngang.
    func canShow(_ request: PaywallRequest) -> Bool {
        guard let top = requests.last else { return true }
        guard requests.count < maxDepth else { return false }

        if let followUp = onboardingFollowUp,
           top.placement == followUp.base,
           request.placement == followUp.closed || request.placement == followUp.purchaseFailed {
            return true
        }

        return request.type.level > top.type.level
    }

    // MARK: - Mời tiếp ở onboarding

    /// Mở một paywall mời tiếp, chồng lên paywall onboarding. Cờ một-lần dùng chung cho
    /// cả hai nên gọi lần thứ hai trong đời máy luôn trả `false`.
    ///
    /// Cờ chỉ được đốt khi paywall **thật sự lên màn**. Đốt trước thì một placement đang
    /// tắt sẽ giết luôn placement kia: bấm đóng lúc `closed` tắt cũng tiêu mất suất, và
    /// `purchaseFailed` dù đang bật cũng không bao giờ hiện nữa.
    @discardableResult
    private func showFollowUpIfNeeded(_ placement: String) -> Bool {
        guard let followUp = onboardingFollowUp else { return false }
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: followUp.onceFlagKey) else { return false }

        // `show` gọi `onClose` ngay khi bị chặn, nhưng đây là lời mời thêm nên không có
        // `onClose` nào — bị chặn thì coi như chưa mời, giữ nguyên suất.
        guard show(placement) else { return false }

        defaults.set(true, forKey: followUp.onceFlagKey)
        return true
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
    ///
    /// Ba nhánh riêng của luồng onboarding, xem ``OnboardingPaywallFollowUp``:
    ///
    /// 1. Đang đóng paywall "mời tiếp khi đóng" → đóng luôn cả paywall onboarding bên
    ///    dưới. Người dùng đã từ chối hai lần, giữ họ lại nữa là phiền.
    /// 2. Đang đóng paywall "mời tiếp khi mua hỏng" → chỉ đóng mình nó, người dùng ở
    ///    lại paywall onboarding để thử gói khác.
    /// 3. Đang đóng chính paywall onboarding → chồng paywall mời tiếp lên **thay vì**
    ///    đóng. Không mở được (đã mời một lần rồi, hoặc placement tắt) thì đóng bình thường.
    public func dismiss() {
        guard let top = requests.last else { return }

        if let followUp = onboardingFollowUp {
            if top.placement == followUp.closed {
                popAndClose()
                // Đóng nốt paywall onboarding bên dưới để onboarding chạy tiếp.
                if requests.last?.placement == followUp.base { popAndClose() }
                return
            }

            if top.placement == followUp.purchaseFailed {
                popAndClose()
                return
            }

            if top.placement == followUp.base, showFollowUpIfNeeded(followUp.closed) {
                return
            }
        }

        popAndClose()
    }

    /// Bốc paywall trên cùng khỏi stack, log rồi bắn `onClose` đúng một lần.
    private func popAndClose() {
        guard let request = requests.popLast() else { return }
        if !isDismissingAfterPurchase {
            MonetAnalytics.logPaywallClosed(request)
        }
        request.onClose()
    }

    /// Đóng cả stack, từ trên xuống.
    ///
    /// Bốc thẳng chứ không gọi ``dismiss()``: nhánh mời tiếp của onboarding có thể đẩy
    /// paywall mới vào stack, vòng lặp sẽ không bao giờ cạn.
    public func dismissAll() {
        while !requests.isEmpty { popAndClose() }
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
        } else if let followUp = onboardingFollowUp,
                  requests.last?.placement == followUp.base {
            // Mua hỏng ngay trên paywall onboarding: chồng lời mời tiếp lên trên, không
            // đụng vào paywall onboarding bên dưới.
            showFollowUpIfNeeded(followUp.purchaseFailed)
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
