import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var viewModel: LevelerViewModel
    @State private var nightMode = Theme.night

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Toggle("Night mode (red)", isOn: $nightMode)
                        .onChange(of: nightMode) { _, v in Theme.night = v }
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
            .toolbarColorScheme(nightMode ? .dark : .light, for: .navigationBar)
        }
        .tint(Theme.accent)
        .foregroundStyle(Theme.primaryText)
        .preferredColorScheme(nightMode ? .dark : .light)
        .id(nightMode)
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
