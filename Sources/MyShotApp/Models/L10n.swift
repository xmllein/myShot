import Foundation

enum AppLanguage: String, Codable, CaseIterable, Identifiable {
    case system
    case zhHans = "zh-Hans"
    case en

    var id: String { rawValue }

    var resolvedIsEnglish: Bool {
        switch self {
        case .en:
            return true
        case .zhHans:
            return false
        case .system:
            let preferred = Locale.preferredLanguages.first?.lowercased() ?? "en"
            return !preferred.hasPrefix("zh")
        }
    }

    func displayName(isEnglish: Bool) -> String {
        switch self {
        case .system:
            return isEnglish ? "Follow System" : "跟随系统"
        case .zhHans:
            return "简体中文"
        case .en:
            return "English"
        }
    }
}

/// Lightweight, zero-dependency bilingual helper for myShot (English & Simplified Chinese).
enum L10n {
    static var isEnglish: Bool = AppLanguage.system.resolvedIsEnglish

    static func sync(language: AppLanguage) {
        isEnglish = language.resolvedIsEnglish
    }

    static func t(_ zh: String, _ en: String) -> String {
        isEnglish ? en : zh
    }

    static func t(_ zh: String, _ en: String, isEnglish: Bool) -> String {
        isEnglish ? en : zh
    }
}
