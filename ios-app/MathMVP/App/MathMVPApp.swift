import SwiftUI

@main
struct MathMVPApp: App {
    var body: some Scene {
        WindowGroup {
            RootView(viewModel: AppViewModel())
        }
    }
}
