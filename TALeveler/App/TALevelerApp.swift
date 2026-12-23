import SwiftUI

@main
struct TALevelerApp: App {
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
