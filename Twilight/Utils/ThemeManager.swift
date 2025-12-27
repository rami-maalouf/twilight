import SwiftUI

struct AppTheme {
    let backgroundGradient: LinearGradient
    let cardBackground: Color
    let textPrimary: Color
    let textSecondary: Color
    let accent: Color
    let success: Color
    let warning: Color
    let actionPrimary: Color
    let actionSecondary: Color
}

class ThemeManager: ObservableObject {
    static let shared = ThemeManager()

    // MARK: - Theme Color (derived from current palette)
    // This provides backward compatibility - all existing themeColor usages
    // will automatically use the current palette's accent color

    @Environment(\.colorScheme) private var systemColorScheme

    var themeColor: Color {
        // Return the accent color from the current palette
        let scheme: ColorScheme = themeMode == .light ? .light : (themeMode == .dark ? .dark : .dark)
        return currentTheme(for: scheme).accent
    }

    // MARK: - New Global Theme Palettes

    // Night Sky - TWILIGHT (Blue/Teal Neon)
    private static let nightTwilightTheme = AppTheme(
        backgroundGradient: LinearGradient(
            colors: [
                Color(hex: "#0a1520"), // Deep twilight
                Color(hex: "#0f2a3d")  // Expressive dark teal
            ],
            startPoint: .top,
            endPoint: .bottom
        ),
        cardBackground: Color(hex: "#1a1a2e").opacity(0.85),
        textPrimary: .white,
        textSecondary: Color(hex: "#8b9dc3"),
        accent: Color(hex: "#00d4ff"), // Neon cyan
        success: Color(hex: "#00ff88"), // Neon green
        warning: Color(hex: "#ff6b35"), // Neon orange
        actionPrimary: Color(hex: "#00b4d8"), // Neon blue (button color)
        actionSecondary: Color(hex: "#2a2a4a")
    )

    // Night Sky - AMETHYST (Purple/Gold Classic)
    private static let nightAmethystTheme = AppTheme(
        backgroundGradient: LinearGradient(
            colors: [
                Color(hex: "#0c1445"), // Deep Midnight Blue
                Color(hex: "#2c1e5e")  // Deep Twilight Purple
            ],
            startPoint: .top,
            endPoint: .bottom
        ),
        cardBackground: Color(hex: "#1c2559").opacity(0.8),
        textPrimary: .white,
        textSecondary: Color(hex: "#a3b1d6"),
        accent: Color(hex: "#4f5bd5"),
        success: Color(hex: "#4cd964"),
        warning: Color(hex: "#ffcc00"),
        actionPrimary: Color(hex: "#4f5bd5"),
        actionSecondary: Color(hex: "#3d426b")
    )

    // Sunset - Light Mode
    private static let sunsetTheme = AppTheme(
        backgroundGradient: LinearGradient(
            colors: [
                Color(hex: "#ff9966"), // Orange
                Color(hex: "#ff5e62")  // Red-Pink
            ],
            startPoint: .top,
            endPoint: .bottom
        ),
        cardBackground: Color.white.opacity(0.85),
        textPrimary: Color(hex: "#2d1b2e"),
        textSecondary: Color(hex: "#5c4b5e"),
        accent: Color(hex: "#2d1b2e"),
        success: Color(hex: "#34c759"),
        warning: Color(hex: "#ff9500"),
        actionPrimary: Color(hex: "#2b1c40"),
        actionSecondary: Color.white.opacity(0.5)
    )

    // MARK: - Color Palette Selection

    enum ColorPalette: String, CaseIterable, Identifiable {
        case twilight = "Twilight"
        case amethyst = "Amethyst"

        var id: String { rawValue }

        var displayName: String {
            switch self {
            case .twilight: return "Twilight (Blue/Teal)"
            case .amethyst: return "Amethyst (Purple/Blue)"
            }
        }
    }

    @AppStorage("twilightColorPalette", store: UserDefaults(suiteName: "group.dev.ambitionsoftware.twilight"))
    var colorPalette: ColorPalette = .twilight {
        didSet {
            objectWillChange.send()
        }
    }

    // MARK: - State

    @AppStorage("twilightThemeMode", store: UserDefaults(suiteName: "group.dev.ambitionsoftware.twilight"))
    var themeMode: ThemeMode = .system {
        didSet {
            objectWillChange.send()
        }
    }

    // Helper to access the current theme properties
    func currentTheme(for scheme: ColorScheme) -> AppTheme {
        let base: AppTheme
        switch themeMode {
        case .light:
            base = Self.sunsetTheme
        case .dark:
            base = colorPalette == .twilight ? Self.nightTwilightTheme : Self.nightAmethystTheme
        case .system:
            if scheme == .dark {
                base = colorPalette == .twilight ? Self.nightTwilightTheme : Self.nightAmethystTheme
            } else {
                base = Self.sunsetTheme
            }
        }
        return base
    }

    var colorScheme: ColorScheme? {
        switch themeMode {
        case .system:
            return nil
        case .light:
            return .light
        case .dark:
            return .dark
        }
    }

    enum ThemeMode: String, CaseIterable, Identifiable {
        case system = "System"
        case light = "Sunset"
        case dark = "Night Sky"

        var id: String { rawValue }
    }
}

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a: UInt64
        let r: UInt64
        let g: UInt64
        let b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (1, 1, 1, 0)
        }

        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }

    func toHex() -> String? {
        let uiColor = UIColor(self)
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0

        guard uiColor.getRed(&r, green: &g, blue: &b, alpha: &a) else {
            return nil
        }

        let rgb: Int = (Int)(r * 255) << 16 | (Int)(g * 255) << 8 | (Int)(b * 255) << 0

        return String(format: "#%06x", rgb)
    }
}
