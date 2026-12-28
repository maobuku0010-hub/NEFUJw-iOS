import SwiftUI

@main
@MainActor
struct NEFUJwApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .tint(AppTheme.color(for: model.themeKey))
        }
    }
}
