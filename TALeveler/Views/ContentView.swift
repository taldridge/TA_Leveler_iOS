import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var viewModel: LevelerViewModel

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    InstrumentView()
                    ConnectionCard()
                    if viewModel.isConnected {
                        StatusCard()
                        SetupCard()
                    }
                    PremiumGateView(feature: "NINA link (TPPA)") {
                        NINACard()
                    }
                    PremiumGateView(feature: "Vibration / resonance") {
                        VibrationCard()
                    }
                    PremiumGateView(feature: "Calibration tools") {
                        CalibrationCard()
                    }
                    PremiumGateView(feature: "DSC / push-to") {
                        DSCCard()
                    }
                    PremiumGateView(feature: "Phone sensor") {
                        PhoneSensorCard()
                    }
                    PremiumCard()
                    if let error = viewModel.errorMessage {
                        Text(error)
                            .font(.callout)
                            .foregroundStyle(Theme.accentRed)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding()
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("TA Leveler")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Theme.background, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
        }
        .tint(Theme.accent)
        .foregroundStyle(Theme.primaryText)
        .preferredColorScheme(.dark)
    }
}

/// Card container with the night palette.
struct NightCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

struct CardTitle: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(.caption.weight(.semibold))
            .foregroundStyle(Theme.secondaryText)
    }
}
