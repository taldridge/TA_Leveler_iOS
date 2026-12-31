import SwiftUI

/// Premium status / purchase. Shown locked with the $19 perpetual
/// license offer; ruler owners unlock automatically on connect.
struct PremiumCard: View {
    @EnvironmentObject private var premium: PremiumGate

    var body: some View {
        NightCard {
            CardTitle(text: "Premium")

            if premium.isPremium {
                Text(premium.unlockedByRuler
                     ? "Unlocked by your ruler."
                     : premium.unlockedByLicense
                     ? "Perpetual license active."
                     : "Unlocked for TestFlight testing.")
                    .foregroundStyle(Theme.primaryText)
            } else {
                Text("DSC/push-to, TPPA link, vibration/resonance, calibration tools. Included with a purchased ruler, or one-time license for DIY builds.")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)

                HStack(spacing: 12) {
                    Button(licenseLabel) {
                        Task { await premium.purchaseLicense() }
                    }
                    Button("Restore") {
                        Task { await premium.restorePurchases() }
                    }
                }
            }

            if PremiumGate.isTestFlight {
                Toggle("Test purchase flow", isOn: $premium.testPurchaseFlow)
                    .toggleStyle(NightToggleStyle())
            }

            if let status = premium.purchaseStatus {
                Text(status).font(.caption).foregroundStyle(Theme.primaryText)
            }
            if let error = premium.purchaseError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(Theme.accentRed)
            }
        }
    }

    private var licenseLabel: String {
        if let product = premium.licenseProduct {
            return "Unlock \(product.displayPrice)"
        }
        return "Unlock $19.99"
    }
}

/// Wrapper: shows content when premium, else a locked placeholder.
struct PremiumGateView<Content: View>: View {
    @EnvironmentObject private var premium: PremiumGate
    let feature: String
    @ViewBuilder var content: Content

    var body: some View {
        if premium.isPremium {
            content
        } else {
            NightCard {
                CardTitle(text: feature)
                Text("Premium feature — included with a purchased ruler, or unlock with the perpetual license below.")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
            }
        }
    }
}
