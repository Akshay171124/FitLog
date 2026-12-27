import SwiftUI
import UIKit

// The Electric look: one accent per tab, adaptive light and dark colours.
// Colours are kept as plain RGB values so contrast can be unit tested.

nonisolated struct RGB: Equatable, Sendable {
    let r: Double
    let g: Double
    let b: Double

    init(hex: UInt32) {
        r = Double((hex >> 16) & 0xFF) / 255
        g = Double((hex >> 8) & 0xFF) / 255
        b = Double(hex & 0xFF) / 255
    }

    // WCAG relative luminance.
    var luminance: Double {
        func lin(_ c: Double) -> Double {
            c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
    }

    // WCAG contrast ratio, 1 to 21.
    func contrast(with other: RGB) -> Double {
        let a = luminance, b = other.luminance
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    var color: Color { Color(red: r, green: g, blue: b) }
}

nonisolated struct ThemeColor: Sendable {
    let light: RGB
    let dark: RGB

    init(_ light: UInt32, _ dark: UInt32) {
        self.light = RGB(hex: light)
        self.dark = RGB(hex: dark)
    }

    init(both: UInt32) {
        self.init(both, both)
    }

    // Follows the iPhone’s light or dark setting.
    var color: Color { Color(uiColor: uiColor) }

    var uiColor: UIColor {
        let l = light, d = dark
        return UIColor { @Sendable traits in
            let c = traits.userInterfaceStyle == .dark ? d : l
            return UIColor(red: c.r, green: c.g, blue: c.b, alpha: 1)
        }
    }
}

nonisolated enum Theme {
    static var background: ThemeColor { ThemeColor(0xF4F5F9, 0x0F1117) }
    static var card: ThemeColor { ThemeColor(0xFFFFFF, 0x191C25) }
    static var inset: ThemeColor { ThemeColor(0xF1F2F6, 0x222632) }
    static var track: ThemeColor { ThemeColor(0xECEEF3, 0x262A36) }
    static var text: ThemeColor { ThemeColor(0x151821, 0xF2F3F7) }
    static var secondaryText: ThemeColor { ThemeColor(0x5F6577, 0x8A8FA2) }
    static var divider: ThemeColor { ThemeColor(0xE8EAF0, 0x252935) }
    static var success: ThemeColor { ThemeColor(0x4D7C0F, 0xA3E635) }
    static var carbs: ThemeColor { ThemeColor(both: 0xFBBF24) }
    static var fat: ThemeColor { ThemeColor(0xEA580C, 0xFF8A00) }
    static var over: ThemeColor { ThemeColor(0xE11D48, 0xFF3D71) }
    // Light-mode card shadow.
    static var cardShadow: Color { Color(red: 0x15 / 255, green: 0x18 / 255, blue: 0x21 / 255).opacity(0.06) }
}

nonisolated enum TabTheme: String, CaseIterable, Hashable, Sendable {
    case food, training, body, progress

    var gradient: (RGB, RGB) {
        switch self {
        case .food: return (RGB(hex: 0xFF8A00), RGB(hex: 0xFFB020))
        case .training: return (RGB(hex: 0x0891B2), RGB(hex: 0x22D3EE))
        case .body: return (RGB(hex: 0x65A30D), RGB(hex: 0xA3E635))
        case .progress: return (RGB(hex: 0x6D28D9), RGB(hex: 0x7C3AED))
        }
    }

    var onHeader: RGB {
        switch self {
        case .food: return RGB(hex: 0x1A1205)
        case .training: return RGB(hex: 0x04212A)
        case .body: return RGB(hex: 0x142004)
        case .progress: return RGB(hex: 0xFFFFFF)
        }
    }

    // Fills, rings, bars, icons, selected tiles and large text.
    var accent: ThemeColor {
        switch self {
        case .food: return ThemeColor(0xD97706, 0xFFB020)
        case .training: return ThemeColor(0x0891B2, 0x22D3EE)
        case .body: return ThemeColor(0x4D7C0F, 0xA3E635)
        case .progress: return ThemeColor(0x7C3AED, 0xA78BFA)
        }
    }

    // Small coloured text: a deeper shade in light mode so it stays readable.
    var accentText: ThemeColor {
        switch self {
        case .food: return ThemeColor(0xB45309, 0xFFB020)
        case .training: return ThemeColor(0x0E7490, 0x22D3EE)
        case .body: return ThemeColor(0x4D7C0F, 0xA3E635)
        case .progress: return ThemeColor(0x7C3AED, 0xA78BFA)
        }
    }

    // Tints the tab bar and the keyboard Done button, so it uses the small-text shade.
    var tabBarTint: ThemeColor { accentText }

    var headerGradient: LinearGradient {
        LinearGradient(colors: [gradient.0.color, gradient.1.color], startPoint: .top, endPoint: .bottom)
    }
}
