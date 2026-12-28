import SwiftUI

struct AppPalette: Identifiable {
    let key: String
    let name: String
    let color: Color
    var id: String { key }
}

enum AppTheme {
    static let defaultKey = "forest"

    static let palettes: [AppPalette] = [
        AppPalette(key: "forest", name: "森林绿", color: Color(hex: 0x2E7D32)),
        AppPalette(key: "ocean", name: "海洋蓝", color: Color(hex: 0x1565C0)),
        AppPalette(key: "violet", name: "紫罗兰", color: Color(hex: 0x6A4C93)),
        AppPalette(key: "orange", name: "活力橙", color: Color(hex: 0xE07B24)),
        AppPalette(key: "rose", name: "玫瑰红", color: Color(hex: 0xC2185B)),
        AppPalette(key: "teal", name: "青碧", color: Color(hex: 0x00897B))
    ]

    static func color(for key: String) -> Color {
        palettes.first(where: { $0.key == key })?.color ?? palettes[0].color
    }

    static func name(for key: String) -> String {
        palettes.first(where: { $0.key == key })?.name ?? palettes[0].name
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        let red = Double((hex >> 16) & 0xFF) / 255
        let green = Double((hex >> 8) & 0xFF) / 255
        let blue = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }
}
