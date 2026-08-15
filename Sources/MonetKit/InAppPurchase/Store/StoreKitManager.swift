//
//  StoreKitManager.swift
//  MonetKit
//

import Foundation
import Observation
import StoreKit

@MainActor
@Observable
public final class StoreKitManager {
    public static let shared = StoreKitManager()
    private init() {}

    /// Products loaded from the App Store, in the order they were requested.
    public private(set) var products: [Product] = []

    /// Ids passed to the most recent `configure(ids:)`, used as the entitlement
    /// fallback set. Defaults to `MonetConfig.defaultProductIDs`.
    private var configuredIDs: [String] = []

    /// Ids with a `Product.products(for:)` request in flight, so two paywalls opening
    /// at once don't fire the same App Store request twice.
    private var inFlightIDs: Set<String> = []

    /// Product ids the user currently owns (active subscriptions / non-consumables).
    public private(set) var purchasedProductIDs: Set<String> = [] {
        didSet {
            let isOwned = !purchasedProductIDs.isEmpty
            if isOwned != UserDefaults.standard.bool(forKey: MonetConfig.entitlementKey) {
                UserDefaults.standard.set(isOwned, forKey: MonetConfig.entitlementKey)
            }
        }
    }

    /// True when the user owns any premium product / is PRO.
    /// Checked globally across views and the paywall manager to block paywall
    /// presentation when true.
    public var isPurchased: Bool {
        !purchasedProductIDs.isEmpty || UserDefaults.standard.bool(forKey: MonetConfig.entitlementKey)
    }

    /// True when the user owns any premium product.
    public var isPremium: Bool { isPurchased }

    private var updatesTask: Task<Void, Never>?

    // MARK: - Kết quả lần mua gần nhất (cho analytics)

    /// Lý do thất bại của lần `purchase` gần nhất, chuỗi tiếng Anh theo spec tracking
    /// ("Payment Cancelled", "Payment Not Allowed"...). `nil` khi lần gần nhất thành công.
    public private(set) var lastPurchaseFailureReason: String?

    /// Lần mua thành công gần nhất có đi qua free trial không.
    public private(set) var lastPurchaseUsedTrial = false

    // MARK: - Setup

    /// Call once at app launch: starts the transaction listener,
    /// loads products, and refreshes current entitlements.
    public func configure(ids: [String]? = nil) async {
        configuredIDs = ids ?? MonetConfig.defaultProductIDs
        listenForTransactions()
        await loadProducts(ids: configuredIDs)
        await refreshEntitlements()
    }

    public func product(for id: String) -> Product? {
        products.first { $0.id == id }
    }

    /// Replace the catalog with exactly `ids`. Use `ensureLoaded(ids:)` to add products
    /// for one paywall without dropping the ones already loaded.
    public func loadProducts(ids: [String]) async {
        do {
            let loaded = try await Product.products(for: ids)
            // Keep the caller's order (App Store returns unordered).
            products = ids.compactMap { id in loaded.first { $0.id == id } }
            #if DEBUG
            print("[StoreKit] loadProducts success: \(products.count)")
            #endif
        } catch {
            #if DEBUG
            print("[StoreKit] loadProducts failed: \(error.localizedDescription)")
            #endif
        }
    }

    /// Load only the ids not already loaded, merging into `products` instead of
    /// replacing it. Safe to call from every paywall on appear.
    public func ensureLoaded(ids: [String]) async {
        let known = Set(products.map(\.id))
        let missing = ids.filter { !known.contains($0) && !inFlightIDs.contains($0) }
        guard !missing.isEmpty else { return }

        inFlightIDs.formUnion(missing)
        defer { inFlightIDs.subtract(missing) }

        do {
            let loaded = try await Product.products(for: missing)
            for id in missing {
                guard let product = loaded.first(where: { $0.id == id }),
                      !products.contains(where: { $0.id == id }) else { continue }
                products.append(product)
            }
            #if DEBUG
            print("[StoreKit] ensureLoaded: requested \(missing.count), catalog now \(products.count)")
            #endif
        } catch {
            #if DEBUG
            print("[StoreKit] ensureLoaded failed: \(error.localizedDescription)")
            #endif
        }
    }

    // MARK: - Purchase / Restore / Entitlements

    /// Buy a product. Finishes the transaction and refreshes entitlements on success.
    /// If the product isn't loaded yet (e.g. an id pushed via Remote Config after
    /// launch), it is fetched on demand before purchasing.
    public func purchase(_ productID: String) async -> PurchaseOutcome {
        lastPurchaseFailureReason = nil
        lastPurchaseUsedTrial = false

        if product(for: productID) == nil,
           let fetched = try? await Product.products(for: [productID]).first {
            products.append(fetched)
        }
        guard let product = product(for: productID) else {
            #if DEBUG
            print("[StoreKit] purchase: product \(productID) not found")
            #endif
            lastPurchaseFailureReason = "Product Not Found"
            return .failed
        }
        do {
            switch try await product.purchase() {
            case .success(let verification):
                guard case .verified(let transaction) = verification else {
                    lastPurchaseFailureReason = "Verification Failed"
                    logPurchaseFailure(product)
                    return .failed
                }
                await transaction.finish()
                purchasedProductIDs.insert(transaction.productID)
                UserDefaults.standard.set(true, forKey: MonetConfig.entitlementKey)
                logPurchaseSuccess(product, transaction: transaction)
                await refreshEntitlements()
                return .success
            case .userCancelled:
                lastPurchaseFailureReason = "Payment Cancelled"
                logPurchaseFailure(product)
                return .cancelled
            case .pending:
                lastPurchaseFailureReason = "Payment Pending"
                return .pending
            @unknown default:
                lastPurchaseFailureReason = "Unknown"
                logPurchaseFailure(product)
                return .failed
            }
        } catch {
            #if DEBUG
            print("[StoreKit] purchase failed: \(error.localizedDescription)")
            #endif
            lastPurchaseFailureReason = Self.failureReason(from: error)
            logPurchaseFailure(product)
            return .failed
        }
    }

    // MARK: - Event mua hàng (frb_*)

    /// Bộ event Firebase bắt buộc theo spec:
    /// `frb_purchase` = `frb_in_app_purchase` (lifetime) + `frb_subscription`,
    /// và `frb_subscription` = `frb_trial` + `frb_paid`.
    private func logPurchaseSuccess(_ product: Product, transaction: Transaction) {
        let usedTrial: Bool
        if #available(iOS 17.2, *) {
            usedTrial = transaction.offer?.paymentMode == .freeTrial
        } else {
            usedTrial = product.hasFreeTrial
        }
        lastPurchaseUsedTrial = usedTrial

        MonetAnalytics.log("frb_purchase")
        if product.subscription != nil {
            MonetAnalytics.log("frb_subscription")
            MonetAnalytics.log(usedTrial ? "frb_trial" : "frb_paid")
        } else {
            MonetAnalytics.log("frb_in_app_purchase")
        }
    }

    /// Spec chỉ yêu cầu event thất bại cho gói subscription.
    private func logPurchaseFailure(_ product: Product) {
        guard product.subscription != nil else { return }
        MonetAnalytics.log("frb_subscribe_fail")
    }

    /// Đổi lỗi StoreKit về chuỗi tiếng Anh cho `reason_fail`.
    private static func failureReason(from error: Error) -> String {
        switch error {
        case StoreKitError.userCancelled:
            return "Payment Cancelled"
        case StoreKitError.networkError:
            return "Network Error"
        case StoreKitError.notAvailableInStorefront:
            return "Not Available In Storefront"
        case StoreKitError.notEntitled:
            return "Not Entitled"
        case StoreKitError.systemError:
            return "System Error"
        case Product.PurchaseError.purchaseNotAllowed:
            return "Payment Not Allowed"
        case Product.PurchaseError.productUnavailable:
            return "Product Unavailable"
        case Product.PurchaseError.invalidQuantity:
            return "Invalid Quantity"
        case Product.PurchaseError.ineligibleForOffer:
            return "Ineligible For Offer"
        default:
            return error.localizedDescription
        }
    }

    /// Restore purchases (sync with the App Store, then re-read entitlements).
    public func restore() async {
        try? await AppStore.sync()
        await refreshEntitlements()
    }

    /// Re-read the user's active entitlements from StoreKit.
    public func refreshEntitlements() async {
        var owned = Set<String>()
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result, transaction.revocationDate == nil {
                owned.insert(transaction.productID)
            }
        }
        if !owned.isEmpty {
            purchasedProductIDs = owned
        } else if UserDefaults.standard.bool(forKey: MonetConfig.entitlementKey) {
            let fallback = configuredIDs.isEmpty ? MonetConfig.defaultProductIDs : configuredIDs
            purchasedProductIDs = Set(fallback)
        } else {
            purchasedProductIDs = []
        }
    }

    // MARK: - Transaction updates (renewals, Ask to Buy, revocations)

    private func listenForTransactions() {
        guard updatesTask == nil else { return }
        updatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                guard let self else { return }
                if case .verified(let transaction) = result {
                    await transaction.finish()
                    await self.refreshEntitlements()
                }
            }
        }
    }
}
