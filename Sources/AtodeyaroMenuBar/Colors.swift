import AppKit
import SwiftUI

/// The web app's two accent colors, light and dark. Everything else is the system's.
extension Color {
    static let action = Color(light: 0x2F6F5E, dark: 0x7CC4AD)
    static let deadline = Color(light: 0xA2561C, dark: 0xE3A06B)

    private init(light: Int, dark: Int) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            let hex = isDark ? dark : light
            return NSColor(
                srgbRed: CGFloat(hex >> 16 & 0xFF) / 255,
                green: CGFloat(hex >> 8 & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1
            )
        })
    }
}
