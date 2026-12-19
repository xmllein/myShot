import AppKit
import SwiftUI

/// How the bars that float over a capture or a pin look: always dark (the default, readable over
/// any screen content), or light and dark with the system.
enum FloatingBarAppearance: String, Codable, CaseIterable, Identifiable {
    case dark
    case system

    var id: String { rawValue }

    func displayName(isEnglish: Bool) -> String {
        switch self {
        case .dark: return L10n.t("始终深色", "Always Dark", isEnglish: isEnglish)
        case .system: return L10n.t("跟随系统", "Match System", isEnglish: isEnglish)
        }
    }

    /// The appearance to give a bar's hosting view: dark, or nil to follow the window (the system).
    var nsAppearance: NSAppearance? {
        self == .dark ? NSAppearance(named: .darkAqua) : nil
    }
}

/// The look of the bars that float over a capture or a pin (the capture toolbar and its rows,
/// the pin's bars), kept in one place so they stay the same as they change. The colors follow the
/// appearance of the view they are in, which `FloatingBarAppearance` sets.
enum FloatingBarStyle {
    private static func isDark(_ appearance: NSAppearance) -> Bool {
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    }

    /// Almost opaque: near-black when dark, near-white when light.
    static let background = Color(nsColor: NSColor(name: nil) { appearance in
        isDark(appearance) ? NSColor(white: 0.11, alpha: 0.94) : NSColor(white: 0.97, alpha: 0.94)
    })

    /// Text, icons, and hairlines on a bar: white when dark, near-black when light. Softer shades
    /// are this with an opacity. Text on a colored fill (a chosen tool, Copy) stays white.
    static let primaryText = Color(nsColor: NSColor(name: nil) { appearance in
        isDark(appearance) ? NSColor.white : NSColor(white: 0.1, alpha: 1)
    })
}
