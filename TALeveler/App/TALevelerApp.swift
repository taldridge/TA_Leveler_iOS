import SwiftUI

@main
struct TALevelerApp: App {
    @StateObject private var viewModel = LevelerViewModel()
    @StateObject private var premium = PremiumGate()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(viewModel)
                .environmentObject(premium)
                .preferredColorScheme(.dark)
        }
    }
}
