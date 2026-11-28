import SwiftUI
import AppKit

extension Color {
    static let yanPink = Color(nsColor: .adaptive(
        light: NSColor(red: 1.00, green: 0.29, blue: 0.66, alpha: 1.0),
        dark: NSColor(red: 1.00, green: 0.42, blue: 0.75, alpha: 1.0)
    ))

    static let yanPinkSoft = Color(nsColor: .adaptive(
        light: NSColor(red: 1.00, green: 0.29, blue: 0.66, alpha: 0.12),
        dark: NSColor(red: 1.00, green: 0.42, blue: 0.75, alpha: 0.18)
    ))

    static let yanSidebarBackground = Color(nsColor: .adaptive(
        light: NSColor(red: 0.99, green: 0.96, blue: 0.98, alpha: 1.0),
        dark: NSColor(red: 0.13, green: 0.11, blue: 0.13, alpha: 1.0)
    ))
}

#if canImport(AppKit)
extension NSColor {
    static func adaptive(light: NSColor, dark: NSColor) -> NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return isDark ? dark : light
        }
    }
}
#endif
