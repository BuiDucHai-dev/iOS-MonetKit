//
//  StoreKitManager.swift
//  MonetKit
//
//  Central manager for in-app purchases (StoreKit 2):
//  loading products, checking entitlements, purchasing, restoring.
//
//  Usage:
//      MonetConfig.defaultProductIDs = StoreProducts.all         // once, at launch
//      await StoreKitManager.shared.configure()                  // at app launch
//      StoreKitManager.shared.isPremium                          // entitlement check
//      await StoreKitManager.shared.purchase("weekly")           // buy
//      await StoreKitManager.shared.restore()                    // restore
//

import Foundation
import Observation
import StoreKit

/// Result of a purchase attempt, simplified for UI consumption.
public enum PurchaseOutcome: Equatable {
    case success
    case cancelled
    case pending    // e.g. Ask to Buy — completes later via Transaction.updates
    case failed
}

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

    // MARK: - Purchase / Restore / Entitlements

    /// Buy a product. Finishes the transaction and refreshes entitlements on success.
    /// If the product isn't loaded yet (e.g. an id pushed via Remote Config after
    /// launch), it is fetched on demand before purchasing.
    public func purchase(_ productID: String) async -> PurchaseOutcome {
        if product(for: productID) == nil,
           let fetched = try? await Product.products(for: [productID]).first {
            products.append(fetched)
        }
        guard let product = product(for: productID) else {
            #if DEBUG
            print("[StoreKit] purchase: product \(productID) not found")
            #endif
            return .failed
        }
        do {
            switch try await product.purchase() {
            case .success(let verification):
                guard case .verified(let transaction) = verification else { return .failed }
                await transaction.finish()
                purchasedProductIDs.insert(transaction.productID)
                UserDefaults.standard.set(true, forKey: MonetConfig.entitlementKey)
                await refreshEntitlements()
                return .success
            case .userCancelled:
                return .cancelled
            case .pending:
                return .pending
            @unknown default:
                return .failed
            }
        } catch {
            #if DEBUG
            print("[StoreKit] purchase failed: \(error.localizedDescription)")
            #endif
            return .failed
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
