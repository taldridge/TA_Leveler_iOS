import SwiftUI

@main
struct TALevelerApp: App {
    @StateObject private var viewModel = LevelerViewModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(viewModel)
                .preferredColorScheme(.dark)
        }
    }
}
