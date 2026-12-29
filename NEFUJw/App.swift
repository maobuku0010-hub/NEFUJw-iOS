import SwiftUI

@main
@MainActor
struct NEFUJwApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .tint(AppTheme.color(for: model.themeKey))
        }
    }
}
