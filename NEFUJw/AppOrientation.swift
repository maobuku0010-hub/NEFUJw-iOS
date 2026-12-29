import UIKit

/// 全局方向控制：普通界面保持竖屏（iPad 保持系统原有横竖屏行为），
/// 全屏网页工具需要时强制横屏，退出后恢复。
enum AppOrientation {
    private static var defaultMask: UIInterfaceOrientationMask {
        UIDevice.current.userInterfaceIdiom == .pad ? .all : .portrait
    }

    private(set) static var supported: UIInterfaceOrientationMask =
        UIDevice.current.userInterfaceIdiom == .pad ? .all : .portrait

    static func lockLandscape() {
        supported = .landscape
        request(.landscape)
    }

    static func restore() {
        supported = defaultMask
        request(.portrait)
    }

    private static func request(_ mask: UIInterfaceOrientationMask) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first else {
            return
        }

        for window in scene.windows {
            updateSupportedOrientations(in: window.rootViewController)
        }

        let preferences = UIWindowScene.GeometryPreferences.iOS(interfaceOrientations: mask)
        scene.requestGeometryUpdate(preferences) { _ in }
    }

    private static func updateSupportedOrientations(in viewController: UIViewController?) {
        guard let viewController else { return }
        viewController.setNeedsUpdateOfSupportedInterfaceOrientations()
        for child in viewController.children {
            updateSupportedOrientations(in: child)
        }
        updateSupportedOrientations(in: viewController.presentedViewController)
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        AppOrientation.supported
    }
}
