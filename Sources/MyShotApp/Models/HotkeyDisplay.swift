import AppKit

/// Turns a hotkey spec from config (e.g. "Opt + A", "cmd+shift+4") into the forms the UI needs,
/// so labels and menu items follow the user's configured hotkeys instead of hardcoded ones.
enum HotkeyDisplay {
    private struct Parsed {
        var control = false
        var option = false
        var shift = false
        var command = false
        var key: String?
    }

    private static func parse(_ spec: String) -> Parsed {
        var parsed = Parsed()
        let tokens = spec.split(whereSeparator: { $0 == "+" || $0.isWhitespace }).map { String($0) }
        for token in tokens {
            switch token.lowercased() {
            case "opt", "option", "alt", "⌥": parsed.option = true
            case "cmd", "command", "super", "meta", "⌘": parsed.command = true
            case "ctrl", "control", "⌃": parsed.control = true
            case "shift", "⇧": parsed.shift = true
            default:
                if token.count == 1, let ch = token.first, ch.isLetter || ch.isNumber {
                    parsed.key = token.lowercased()
                } else if HotkeyManager.isFunctionKeyToken(token) {
                    parsed.key = token.lowercased()
                }
            }
        }
        return parsed
    }

    /// "Opt + A" → "⌥A". Falls back to the raw spec when it cannot be parsed.
    static func symbols(_ spec: String) -> String {
        let p = parse(spec)
        guard let key = p.key else { return spec }
        var out = ""
        if p.control { out += "⌃" }
        if p.option { out += "⌥" }
        if p.shift { out += "⇧" }
        if p.command { out += "⌘" }
        return out + key.uppercased()
    }

    /// Key equivalent and modifier mask for an NSMenuItem, or nil when the spec cannot be parsed.
    /// F1–F12 use AppKit's function-key characters, which the menu shows as "F5".
    static func menuKeyEquivalent(_ spec: String) -> (key: String, modifiers: NSEvent.ModifierFlags)? {
        let p = parse(spec)
        guard var key = p.key else { return nil }
        if HotkeyManager.isFunctionKeyToken(key), let number = Int(key.dropFirst()),
           let scalar = UnicodeScalar(UInt32(NSF1FunctionKey + number - 1)) {
            key = String(Character(scalar))
        }
        var mods: NSEvent.ModifierFlags = []
        if p.control { mods.insert(.control) }
        if p.option { mods.insert(.option) }
        if p.shift { mods.insert(.shift) }
        if p.command { mods.insert(.command) }
        return (key, mods)
    }
}
