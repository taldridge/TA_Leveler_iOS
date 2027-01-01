import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var viewModel: LevelerViewModel
    @AppStorage("nightMode") private var nightMode = true

    var body: some View {
        let _ = { Theme.currentNight = nightMode }()
        TabView {
        NavigationStack {
            GeometryReader { geo in
            ScrollView {
                VStack(spacing: 16) {
                    // Instrument screen fills the viewport; cards
                    // start below the fold (scroll to reach).
                    VStack(spacing: 16) {
                    Text("TA Leveler")
                        .font(.title2.bold())
                        .foregroundStyle(Theme.primaryText)
                        .frame(maxWidth: .infinity, alignment: .center)
                    Toggle("Night mode (red)", isOn: $nightMode)
                        .toggleStyle(NightToggleStyle())
                    InstrumentView()
                    Spacer(minLength: 0)
                    }
                    .frame(minHeight: geo.size.height)
                    if PremiumGate.isTestFlight {
                        ConnectionCard()
                        if viewModel.isConnected {
                            StatusCard()
                            SetupCard()
                        }
                    }
                    // Free v1.0: premium hidden entirely (no locked
                    // cards, no purchase path) until IAP update.
                    // TestFlight builds show premium for testing.
                    if PremiumGate.isTestFlight {
                    PremiumGateView(feature: "NINA link (TPPA)") {
                        NINACard()
                    }
                    PremiumGateView(feature: "Calibration tools") {
                        CalibrationCard()
                    }
                    PremiumGateView(feature: "DSC / push-to") {
                        DSCCard()
                    }
                    PremiumCard()
                    }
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
            .navigationTitle("")
            .navigationBarHidden(true)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Theme.background, for: .navigationBar)
            .toolbarColorScheme(nightMode ? .dark : .light, for: .navigationBar)
            }
        }
        .tabItem { Label("Leveler", systemImage: "level") }
        if PremiumGate.isTestFlight {
            ScrollView {
                PremiumGateView(feature: "Vibration / resonance") {
                    VibrationCard()
                }
                .padding()
            }
            .background(Theme.background.ignoresSafeArea())
            .tabItem { Label("Vibration", systemImage: "waveform.path.ecg") }
        }
        }
        .tint(Theme.accent)
        .foregroundStyle(Theme.primaryText)
        .preferredColorScheme(nightMode ? .dark : .light)
        .statusBarHidden(nightMode)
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
