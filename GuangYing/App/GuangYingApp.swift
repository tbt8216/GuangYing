import SwiftUI

@main
struct GuangYingApp: App {
    var body: some Scene {
        WindowGroup {
            HomeView()
                .preferredColorScheme(.dark)
                .tint(AppTheme.accent)
        }
    }
}
