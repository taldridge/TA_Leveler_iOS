import SwiftUI

/// Tab-launched functions; Level is Home, always one tap away.
/// Free v1.0: premium/board tabs hidden outside TestFlight.
struct ContentView: View {
    @EnvironmentObject private var viewModel: LevelerViewModel
    @AppStorage("nightMode") private var nightMode = true
    @State private var tab = 0

    var body: some View {
        let _ = { Theme.currentNight = nightMode }()
        TabView(selection: $tab) {
            // Home: instrument only, fills screen.
            ScrollView {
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
                .padding()
            }
            .background(Theme.background.ignoresSafeArea())
            .tabItem { Label("Level", systemImage: "level") }
            .tag(0)

            if PremiumGate.isTestFlight {
                screen { PremiumGateView(feature: "Vibration / resonance") { VibrationCard() } }
                    .tabItem { Label("Vibration", systemImage: "waveform.path.ecg") }
                    .tag(1)
                screen { PremiumGateView(feature: "DSC / push-to") { DSCCard() } }
                    .tabItem { Label("DSC", systemImage: "scope") }
                    .tag(2)
                screen { PremiumGateView(feature: "NINA link (TPPA)") { NINACard() } }
                    .tabItem { Label("TPPA", systemImage: "target") }
                    .tag(3)
                ScrollView {
                    VStack(spacing: 16) {
                        ConnectionCard()
                        if viewModel.isConnected {
                            StatusCard()
                            SetupCard()
                        }
                        PremiumGateView(feature: "Calibration tools") { CalibrationCard() }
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
                .tabItem { Label("More", systemImage: "ellipsis.circle") }
                .tag(4)
            }
        }
        .tint(Theme.accent)
        .toolbarBackground(Theme.background, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
        .toolbarColorScheme(nightMode ? .dark : .light, for: .tabBar)
        .foregroundStyle(Theme.primaryText)
        .preferredColorScheme(nightMode ? .dark : .light)
        .statusBarHidden(nightMode)
        .id(nightMode)
    }

    private func screen<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ScrollView {
            content()
                .padding()
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.background.ignoresSafeArea())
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
