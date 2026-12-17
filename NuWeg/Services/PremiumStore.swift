import Foundation
import Observation
import StoreKit

/// Premium via StoreKit 2: maandabonnement, jaarabonnement en eenmalige aankoop.
@MainActor
@Observable
final class PremiumStore {
    static let shared = PremiumStore()

    private(set) var isPremium: Bool
    private(set) var products: [Product] = []
    private(set) var isLoading = false
    private(set) var purchaseInProgress = false
    var lastError: String?

    @ObservationIgnored private var updatesTask: Task<Void, Never>?
    private static let cacheKey = "premium.active"

    private init() {
        // Laatst bekende stand, zodat de app zonder verbinding niet even gratis lijkt.
        isPremium = UserDefaults.standard.bool(forKey: Self.cacheKey)
    }

    func start() {
        guard updatesTask == nil else { return }
        updatesTask = Task { [weak self] in
            for await update in Transaction.updates {
                if case let .verified(transaction) = update {
                    await transaction.finish()
                }
                await self?.refreshEntitlements()
            }
        }
        Task {
            await refreshEntitlements()
            await loadProducts()
        }
    }

    func loadProducts() async {
        guard products.isEmpty, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        let loaded = (try? await Product.products(for: AppConfig.Product.all)) ?? []
        // Vaste volgorde: per maand, per jaar, eenmalig.
        products = AppConfig.Product.all.compactMap { id in loaded.first { $0.id == id } }
    }

    func refreshEntitlements() async {
        var active = false
        for await entitlement in Transaction.currentEntitlements {
            guard case let .verified(transaction) = entitlement,
                  AppConfig.Product.all.contains(transaction.productID),
                  transaction.revocationDate == nil
            else { continue }
            active = true
        }
        isPremium = active
        UserDefaults.standard.set(active, forKey: Self.cacheKey)
    }

    func purchase(_ product: Product) async {
        purchaseInProgress = true
        defer { purchaseInProgress = false }
        do {
            switch try await product.purchase() {
            case let .success(verification):
                if case let .verified(transaction) = verification {
                    await transaction.finish()
                    await refreshEntitlements()
                } else {
                    lastError = String(localized: "De aankoop kon niet worden gecontroleerd.")
                }
            case .pending:
                lastError = String(localized: "De aankoop wacht op goedkeuring.")
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            lastError = String(localized: "De aankoop is niet gelukt. Probeer het later opnieuw.")
        }
    }

    /// Aankoop herstellen.
    func restore() async {
        purchaseInProgress = true
        defer { purchaseInProgress = false }
        do {
            try await AppStore.sync()
            await refreshEntitlements()
            if !isPremium {
                lastError = String(localized: "Er is geen eerdere aankoop gevonden.")
            }
        } catch {
            lastError = String(localized: "Herstellen is niet gelukt. Probeer het later opnieuw.")
        }
    }
}
