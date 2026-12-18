import Carbon
import Foundation

enum HotkeyAction: UInt32, CaseIterable {
    case captureArea = 1
    case captureLastArea = 2
    case captureWindowUnderCursor = 3
    case pinFromClipboard = 4
    case captureDelayed = 5
    case captureOCR = 6
    case captureRecord = 7
    case openHistory = 8
    case scrollCapture = 9
    case frameClipboard = 10
    case captureFullScreen = 11
}

final class HotkeyManager {
    private var hotKeyRefs: [EventHotKeyRef?] = []
    private var eventHandlerRef: EventHandlerRef?
    private let onTrigger: (HotkeyAction) -> Void

    private static var activeInstance: HotkeyManager?

    init(onTrigger: @escaping (HotkeyAction) -> Void) {
        self.onTrigger = onTrigger
        HotkeyManager.activeInstance = self
        installHandler()
    }

    deinit {
        unregisterAll()
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
        }
    }

    /// Registers every hotkey in `config` (an unparsable spec falls back to that action's default)
    /// and returns the actions that could not be registered, usually because another app owns
    /// the combination or two actions share one.
    @discardableResult
    func registerAll(from config: HotkeyConfigModel) -> Set<HotkeyAction> {
        unregisterAll()
        let defaults = HotkeyConfigModel()
        var failed: Set<HotkeyAction> = []
        for action in HotkeyAction.allCases {
            let spec = config[action]
            // No hotkey set (cleared by the user, or one of the actions that has none by default).
            if spec.trimmingCharacters(in: .whitespaces).isEmpty { continue }
            guard let parsed = HotkeyManager.parse(spec) ?? HotkeyManager.parse(defaults[action]) else {
                failed.insert(action)
                continue
            }
            var hotKeyRef: EventHotKeyRef?
            let hotKeyID = EventHotKeyID(signature: OSType(0x4D534854), id: action.rawValue) // 'MSHT'
            let status = RegisterEventHotKey(parsed.0, parsed.1, hotKeyID, GetApplicationEventTarget(), 0, &hotKeyRef)
            if status == noErr {
                hotKeyRefs.append(hotKeyRef)
            } else {
                failed.insert(action)
                NSLog("[myShot] Failed to register hotkey \(spec) (status=\(status))")
            }
        }
        return failed
    }

    /// Releases every hotkey, e.g. while Preferences records a new one, so pressing the
    /// current combination does not start a capture.
    func unregisterAll() {
        for ref in hotKeyRefs {
            if let ref {
                UnregisterEventHotKey(ref)
            }
        }
        hotKeyRefs.removeAll()
    }

    private func installHandler() {
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let callback: EventHandlerUPP = { _, eventRef, _ in
            guard let eventRef else { return noErr }
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(
                eventRef,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hotKeyID
            )
            if status == noErr, let action = HotkeyAction(rawValue: hotKeyID.id) {
                DispatchQueue.main.async {
                    HotkeyManager.activeInstance?.onTrigger(action)
                }
            }
            return noErr
        }
        InstallEventHandler(GetApplicationEventTarget(), callback, 1, &eventType, nil, &eventHandlerRef)
    }

    /// Key tokens a hotkey spec may use, with their (layout-independent) ANSI key codes.
    static let keyCodesByToken: [String: UInt32] = [
        "a": UInt32(kVK_ANSI_A), "b": UInt32(kVK_ANSI_B), "c": UInt32(kVK_ANSI_C), "d": UInt32(kVK_ANSI_D),
        "e": UInt32(kVK_ANSI_E), "f": UInt32(kVK_ANSI_F), "g": UInt32(kVK_ANSI_G), "h": UInt32(kVK_ANSI_H),
        "i": UInt32(kVK_ANSI_I), "j": UInt32(kVK_ANSI_J), "k": UInt32(kVK_ANSI_K), "l": UInt32(kVK_ANSI_L),
        "m": UInt32(kVK_ANSI_M), "n": UInt32(kVK_ANSI_N), "o": UInt32(kVK_ANSI_O), "p": UInt32(kVK_ANSI_P),
        "q": UInt32(kVK_ANSI_Q), "r": UInt32(kVK_ANSI_R), "s": UInt32(kVK_ANSI_S), "t": UInt32(kVK_ANSI_T),
        "u": UInt32(kVK_ANSI_U), "v": UInt32(kVK_ANSI_V), "w": UInt32(kVK_ANSI_W), "x": UInt32(kVK_ANSI_X),
        "y": UInt32(kVK_ANSI_Y), "z": UInt32(kVK_ANSI_Z),
        "0": UInt32(kVK_ANSI_0), "1": UInt32(kVK_ANSI_1), "2": UInt32(kVK_ANSI_2), "3": UInt32(kVK_ANSI_3),
        "4": UInt32(kVK_ANSI_4), "5": UInt32(kVK_ANSI_5), "6": UInt32(kVK_ANSI_6), "7": UInt32(kVK_ANSI_7),
        "8": UInt32(kVK_ANSI_8), "9": UInt32(kVK_ANSI_9),
        "f1": UInt32(kVK_F1), "f2": UInt32(kVK_F2), "f3": UInt32(kVK_F3), "f4": UInt32(kVK_F4),
        "f5": UInt32(kVK_F5), "f6": UInt32(kVK_F6), "f7": UInt32(kVK_F7), "f8": UInt32(kVK_F8),
        "f9": UInt32(kVK_F9), "f10": UInt32(kVK_F10), "f11": UInt32(kVK_F11), "f12": UInt32(kVK_F12)
    ]

    /// F1–F12 never type text, so they may be used on their own, without ⌘, ⌥ or ⌃.
    static func isFunctionKeyToken(_ token: String) -> Bool {
        let lower = token.lowercased()
        guard lower.hasPrefix("f"), let number = Int(lower.dropFirst()) else { return false }
        return (1...12).contains(number)
    }

    /// Whether `spec` is ⌥ (with or without ⇧) and a letter or digit, without ⌘ or ⌃. Such a
    /// combination types a character (å, ß, ø, ¡…) in every app, and a global hotkey takes it away.
    /// It still works as a hotkey; Settings only warns about it.
    static func takesTypedCharacter(_ spec: String) -> Bool {
        guard let parsed = parse(spec) else { return false }
        let (code, mods) = parsed
        guard mods & UInt32(optionKey) != 0, mods & UInt32(cmdKey | controlKey) == 0 else { return false }
        return !keyCodesByToken.contains { isFunctionKeyToken($0.key) && $0.value == code }
    }

    static func parse(_ spec: String) -> (UInt32, UInt32)? {
        var mods: UInt32 = 0
        var keyCode: UInt32?
        let tokens = spec.split(whereSeparator: { $0 == "+" || $0.isWhitespace }).map { String($0).lowercased() }

        for token in tokens {
            switch token {
            case "opt", "option", "alt", "⌥": mods |= UInt32(optionKey)
            case "cmd", "command", "super", "meta", "⌘": mods |= UInt32(cmdKey)
            case "ctrl", "control", "⌃": mods |= UInt32(controlKey)
            case "shift", "⇧": mods |= UInt32(shiftKey)
            default:
                if let code = keyCodesByToken[token] {
                    keyCode = code
                }
            }
        }
        guard let code = keyCode else { return nil }
        return (code, mods)
    }

    /// Spec ("Ctrl + Opt + Shift + Cmd + A", "F5") for a key press, or nil when the key is not a
    /// letter, digit, or F1–F12, or when a letter or digit comes without ⌘, ⌥ or ⌃ (⇧ alone would
    /// steal ordinary typing).
    static func spec(keyCode: UInt16, control: Bool, option: Bool, shift: Bool, command: Bool) -> String? {
        guard let token = keyCodesByToken.first(where: { $0.value == UInt32(keyCode) })?.key,
              control || option || command || isFunctionKeyToken(token) else {
            return nil
        }
        var parts: [String] = []
        if control { parts.append("Ctrl") }
        if option { parts.append("Opt") }
        if shift { parts.append("Shift") }
        if command { parts.append("Cmd") }
        parts.append(token.uppercased())
        return parts.joined(separator: " + ")
    }

    /// Actions whose hotkey is the same combination as another action's.
    static func duplicateActions(in config: HotkeyConfigModel) -> Set<HotkeyAction> {
        var byCombo: [String: [HotkeyAction]] = [:]
        for action in HotkeyAction.allCases {
            guard let parsed = parse(config[action]) else { continue }
            byCombo["\(parsed.0)-\(parsed.1)", default: []].append(action)
        }
        return Set(byCombo.values.filter { $0.count > 1 }.flatMap { $0 })
    }
}
