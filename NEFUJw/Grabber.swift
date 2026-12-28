import Foundation
import UserNotifications

/// 抢课引擎扫描的教务课程类别。
enum GrabberCategory: String, CaseIterable, Identifiable {
    case gg
    case bx
    case xx
    case yy
    case kf

    var id: String { rawValue }

    var name: String {
        switch self {
        case .gg: return "公选课"
        case .bx: return "必修"
        case .xx: return "选修"
        case .yy: return "英语分级"
        case .kf: return "个性化"
        }
    }

    static var allValues: Set<String> {
        Set(allCases.map { $0.rawValue })
    }
}

/// 抢课助手原生面板配置。默认扫描全部类别、间隔 2 秒、提前量 800 毫秒。
struct GrabberConfig: Codable, Equatable {
    var targets: String = ""
    var cats: Set<String> = GrabberCategory.allValues
    var interval: Int = 2000
    var lead: Int = 800
    var stopOnDone: Bool = true
    var conflict: Bool = false
    var notify: Bool = false

    /// 规范化数值范围，避免历史配置或异常输入越界。
    func normalized() -> GrabberConfig {
        var value = self
        value.interval = min(max(value.interval, 800), 60000)
        value.lead = min(max(value.lead, 0), 60000)
        value.cats = value.cats.intersection(GrabberCategory.allValues)
        return value
    }

    /// 传给页面内引擎的 JSON 字符串。
    func jsJSON() -> String {
        var catMap: [String: Bool] = [:]
        for category in GrabberCategory.allCases {
            catMap[category.rawValue] = cats.contains(category.rawValue)
        }
        let payload: [String: Any] = [
            "ta": targets,
            "cats": catMap,
            "interval": interval,
            "lead": lead,
            "stopOnDone": stopOnDone,
            "conflict": conflict,
            "notify": notify
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let text = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return text
    }
}

/// 抢课结果系统通知。需要通知权限；应用在前台时也显示横幅。
final class GrabberNotifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = GrabberNotifier()

    func activate() {
        UNUserNotificationCenter.current().delegate = self
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    static func requestAuthorization() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    /// 发送本地通知；未授权或失败时返回 false，由调用方降级为应用内提示。
    static func send(title: String, body: String) async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            break
        default:
            return false
        }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 0.2, repeats: false)
        let request = UNNotificationRequest(
            identifier: "nefujw-grabber-\(UUID().uuidString)",
            content: content,
            trigger: trigger
        )
        do {
            try await center.add(request)
            return true
        } catch {
            return false
        }
    }
}
