import SwiftUI

@main
struct DeskApp: App {
    init() {
        Prefs.registerDefaults()
        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = UIColor(DeskTheme.background)
        appearance.titleTextAttributes = [.foregroundColor: UIColor.white]
        appearance.largeTitleTextAttributes = [.foregroundColor: UIColor.white]
        UINavigationBar.appearance().standardAppearance = appearance
        UINavigationBar.appearance().scrollEdgeAppearance = appearance
    }

    var body: some Scene {
        WindowGroup {
            HomeView()
                .tint(DeskTheme.accent)
                .preferredColorScheme(.dark)
        }
    }
}
