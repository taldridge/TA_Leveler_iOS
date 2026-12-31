import Foundation
import StoreKit

/// Premium perpetual license gating (product structure, Dec 22 2026).
///
/// Two unlock paths, either suffices:
/// 1. Purchased ruler: board serial read over BLE on connect
///    (serial in GATT pending firmware; cached after first pairing).
/// 2. Standalone license: $19 non-consumable IAP for DIY builders
///    (Apple Guideline 3.1.4: hardware unlock must offer IAP option;
///    no external license keys / QR codes per 3.1.1).
@MainActor
final class PremiumGate: ObservableObject {
    static let licenseProductID = "com.taastro.taleveler.premium"

    @Published private(set) var unlockedByRuler: Bool {
        didSet { UserDefaults.standard.set(unlockedByRuler, forKey: "premium.rulerSerial") }
    }
    @Published private(set) var unlockedByLicense = false
    @Published private(set) var licenseProduct: Product?
    @Published var purchaseError: String?
    @Published var purchaseStatus: String?

    /// Debug: disable TestFlight auto-unlock to test purchase flow.
    @Published var testPurchaseFlow = UserDefaults.standard.bool(forKey: "premium.testPurchaseFlow") {
        didSet { UserDefaults.standard.set(testPurchaseFlow, forKey: "premium.testPurchaseFlow") }
    }
    var isPremium: Bool {
        unlockedByRuler || unlockedByLicense
            || (Self.isTestFlight && !testPurchaseFlow)
    }
    /// TestFlight builds unlock premium for testing; App Store
    /// builds do not (sandbox receipt only in TestFlight).
    static var isTestFlight: Bool {
        Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"
    }

    init() {
        unlockedByRuler = UserDefaults.standard.bool(forKey: "premium.rulerSerial")
        Task { await refreshLicense() }
        Task { await listenForTransactions() }
    }

    /// Called when a ruler connects and its serial is read.
    /// TODO(firmware): serial characteristic not in GATT yet —
    /// add before UUIDs freeze. Until then, callers pass nil and
    /// only the IAP path can unlock.
    func rulerConnected(serial: String?) {
        guard let serial, !serial.isEmpty else { return }
        unlockedByRuler = true
    }

    func refreshLicense() async {
        do {
            let products = try await Product.products(for: [Self.licenseProductID])
            licenseProduct = products.first
        } catch {
            purchaseError = error.localizedDescription
        }
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               transaction.productID == Self.licenseProductID,
               transaction.revocationDate == nil {
                unlockedByLicense = true
            }
        }
    }

    func purchaseLicense() async {
        guard let product = licenseProduct else {
            purchaseError = "License product not available yet."
            return
        }
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                if case .unverified(_, let error) = verification {
                    purchaseStatus = "Unverified: \(error.localizedDescription)"
                }
                if case .verified(let transaction) = verification {
                    unlockedByLicense = true
                    purchaseStatus = "Purchase complete."
                    await transaction.finish()
                }
            case .userCancelled:
                purchaseStatus = "Purchase cancelled."
            case .pending:
                purchaseStatus = "Purchase pending approval."
            @unknown default:
                break
            }
        } catch {
            purchaseError = error.localizedDescription
        }
    }

    func restorePurchases() async {
        purchaseStatus = "Restoring..."
        try? await AppStore.sync()
        await refreshLicense()
        purchaseStatus = unlockedByLicense ? "License restored." : "No license found for this account."
    }

    private func listenForTransactions() async {
        for await result in Transaction.updates {
            if case .verified(let transaction) = result,
               transaction.productID == Self.licenseProductID,
               transaction.revocationDate == nil {
                unlockedByLicense = true
                await transaction.finish()
            }
        }
    }
}
