import SwiftUI
import UIKit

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
        .toolbar(.hidden, for: .tabBar)
        .safeAreaInset(edge: .bottom) {
            if PremiumGate.isTestFlight {
                HStack {
                    tabButton(0, "Level", "level")
                    tabButton(1, "Vibration", "waveform.path.ecg")
                    tabButton(2, "DSC", "scope")
                    tabButton(3, "TPPA", "target")
                    tabButton(4, "More", "ellipsis.circle")
                }
                .padding(.vertical, 6)
                .background(Theme.background)
            }
        }
    }

    private func tabButton(_ index: Int, _ title: String,
                           _ icon: String) -> some View {
        Button { tab = index } label: {
            VStack(spacing: 2) {
                Image(systemName: icon)
                Text(title).font(.caption2)
            }
            .foregroundStyle(tab == index ? Theme.accentRed
                                          : Theme.secondaryText)
            .frame(maxWidth: .infinity, minHeight: 52)
            .contentShape(Rectangle())
        }
    }

    private func applyTabBarAppearance() {
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = nightMode ? .black
            : UIColor(white: 0.96, alpha: 1)
        let normal = nightMode
            ? UIColor(red: 0.62, green: 0.16, blue: 0.11, alpha: 1)
            : UIColor(white: 0.22, alpha: 1)
        let selected = nightMode
            ? UIColor(red: 1.0, green: 0.18, blue: 0.10, alpha: 1)
            : UIColor(red: 0.80, green: 0.05, blue: 0.02, alpha: 1)
        for item in [appearance.stackedLayoutAppearance,
                     appearance.inlineLayoutAppearance,
                     appearance.compactInlineLayoutAppearance] {
            item.normal.iconColor = normal
            item.normal.titleTextAttributes = [.foregroundColor: normal]
            item.selected.iconColor = selected
            item.selected.titleTextAttributes = [.foregroundColor: selected]
        }
        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance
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
