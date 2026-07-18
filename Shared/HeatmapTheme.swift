import SwiftUI

// MARK: - Appearance Setting

enum AppearanceMode: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: return "System"
        case .light:  return "Light"
        case .dark:   return "Dark"
        }
    }

    var colorScheme: ColorScheme {
        switch self {
        case .system:
            let isDark = NSApplication.shared.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark ? .dark : .light
        case .light:  return .light
        case .dark:   return .dark
        }
    }
}

// MARK: - GitHub-style Heatmap Colors (adaptive)

/// GitHub contribution graph colors that adapt to light/dark mode.
/// Light: #ebedf0, #9be9a8, #40c463, #30a14e, #216e39
/// Dark:  white@0.09, #0e4429, #006d32, #26a641, #39d353
enum HeatmapTheme {

    // MARK: Cell colors

    static func emptyColor(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.09)
            : Color(red: 0.92, green: 0.93, blue: 0.94) // #ebedf0
    }

    static func levelColors(for scheme: ColorScheme) -> [Color] {
        if scheme == .dark {
            return [
                Color.white.opacity(0.09),                      // 0
                Color(red: 0.055, green: 0.267, blue: 0.161),   // 1-2: #0e4429
                Color(red: 0.0,   green: 0.427, blue: 0.196),   // 3-4: #006d32
                Color(red: 0.149, green: 0.651, blue: 0.255),    // 5-6: #26a641
                Color(red: 0.224, green: 0.827, blue: 0.325),    // 7+:  #39d353
            ]
        } else {
            return [
                Color(red: 0.92, green: 0.93, blue: 0.94),       // 0:   #ebedf0
                Color(red: 0.608, green: 0.914, blue: 0.659),    // 1-2: #9be9a8
                Color(red: 0.251, green: 0.769, blue: 0.388),    // 3-4: #40c463
                Color(red: 0.188, green: 0.631, blue: 0.306),    // 5-6: #30a14e
                Color(red: 0.129, green: 0.431, blue: 0.224),    // 7+:  #216e39
            ]
        }
    }

    static func cellColor(for count: Int, scheme: ColorScheme) -> Color {
        let colors = levelColors(for: scheme)
        switch count {
        case 0:    return colors[0]
        case 1...2: return colors[1]
        case 3...4: return colors[2]
        case 5...6: return colors[3]
        default:   return colors[4]
        }
    }

    // MARK: Accent green

    static func accentGreen(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.224, green: 0.827, blue: 0.325)  // #39d353
            : Color(red: 0.188, green: 0.631, blue: 0.306)  // #30a14e
    }

    // MARK: Future cell border

    static func futureBorder(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.18)
            : Color.black.opacity(0.12)
    }

    // MARK: Card / surface backgrounds

    static func cardBackground(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.05)
            : Color.black.opacity(0.04)
    }

    // MARK: Muted text

    static func mutedText(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.4)
            : Color.black.opacity(0.45)
    }

    static func faintText(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.35)
            : Color.black.opacity(0.3)
    }

    // MARK: Warm accent (streaks / energy)

    static func accentWarm(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 1.0, green: 0.74, blue: 0.30)   // warm gold
            : Color(red: 0.82, green: 0.52, blue: 0.10)   // deep amber
    }

    // MARK: Danger accent (overdue / at-risk / denied)

    /// Used for overdue, denied-permission, or hard-warning states.
    /// Distinct from `accentWarm` (which is used for streaks / energy).
    static func accentDanger(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 1.0,  green: 0.45, blue: 0.42)
            : Color(red: 0.78, green: 0.25, blue: 0.22)
    }

    // MARK: Layout tokens

    /// Horizontal padding for tab pages (Home, Trackers, Insights, System).
    static let pageHorizontalPadding: CGFloat = 20
    /// Top padding to clear the toolbar / title area on tab pages.
    static let pageTopPadding: CGFloat = 76
    /// Standard card corner radius across the app.
    static let cardRadius: CGFloat = 12
    /// Standard internal padding inside a card.
    static let cardPadding: CGFloat = 14
    /// Vertical gap between sibling cards inside a section.
    static let cardGap: CGFloat = 10
    /// Vertical gap between distinct sections on a page.
    static let sectionGap: CGFloat = 24

    // MARK: Typography

    static let statNumber: Font = .system(size: 28, weight: .bold, design: .rounded)
    static let statLabel: Font = .system(size: 11, weight: .medium)
    static let sectionTitle: Font = .system(size: 11, weight: .semibold)

    /// Serif identity headline used at the top of every tab page.
    static let pageHeaderFont: Font = .system(size: 30, weight: .regular, design: .serif)
    /// Smaller serif headline used at the top of sheets (e.g. Settings).
    static let sheetHeaderFont: Font = .system(size: 26, weight: .regular, design: .serif)
    /// Section label sitting above a group of cards (PAGE level eyebrow).
    static let sectionLabelFont: Font = .system(size: 11, weight: .semibold)
    static let sectionLabelTracking: CGFloat = 1.0
    /// Eyebrow used inside a single card (e.g. "TODAY" inside the Today card).
    static let cardEyebrowFont: Font = .system(size: 11, weight: .semibold)
    static let cardEyebrowTracking: CGFloat = 0.8

    // MARK: Greeting

    static var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 0..<5:   return "Burning the midnight oil"
        case 5..<12:  return "Good morning"
        case 12..<17: return "Good afternoon"
        case 17..<21: return "Good evening"
        default:      return "Wrapping up the day"
        }
    }
}
