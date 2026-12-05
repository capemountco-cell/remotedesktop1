import SwiftUI

@main
struct DeskApp: App {
    init() {
        Prefs.registerDefaults()
        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = UIColor(DeskTheme.background)
        appearance.shadowColor = UIColor(DeskTheme.hairline)
        appearance.titleTextAttributes = [.foregroundColor: UIColor(DeskTheme.textPrimary)]
        appearance.largeTitleTextAttributes = [
            .foregroundColor: UIColor(DeskTheme.textPrimary),
            .font: UIFont.systemFont(ofSize: 34, weight: .light),
        ]
        UINavigationBar.appearance().standardAppearance = appearance
        UINavigationBar.appearance().scrollEdgeAppearance = appearance
    }

    var body: some Scene {
        WindowGroup {
            HomeView()
                .tint(DeskTheme.textPrimary)
                .preferredColorScheme(.dark)
        }
    }
}
