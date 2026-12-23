import SwiftUI
import UIKit

@main
struct TALevelerApp: App {
    init() {
        // Night instrument: never auto-dim/lock while in use.
        UIApplication.shared.isIdleTimerDisabled = true
        // Red nav-bar title (toolbarForegroundStyle is macOS-only).
        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = .black
        appearance.titleTextAttributes = [.foregroundColor: UIColor(red: 0.95, green: 0.28, blue: 0.18, alpha: 1)]
        appearance.largeTitleTextAttributes = [.foregroundColor: UIColor(red: 0.95, green: 0.28, blue: 0.18, alpha: 1)]
        UINavigationBar.appearance().standardAppearance = appearance
        UINavigationBar.appearance().scrollEdgeAppearance = appearance
        UINavigationBar.appearance().compactAppearance = appearance
    }
    @StateObject private var viewModel = LevelerViewModel()
    @StateObject private var premium = PremiumGate()
    @StateObject private var tppa = TPPAClient()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(viewModel)
                .environmentObject(premium)
                .environmentObject(tppa)
                .preferredColorScheme(.dark)
        }
    }
}
