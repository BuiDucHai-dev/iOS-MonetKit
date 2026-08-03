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
