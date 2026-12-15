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

    func registerAll(from config: HotkeyConfigModel) {
        unregisterAll()
        register(action: .captureArea, spec: config.capture_area, fallbackCode: UInt32(kVK_ANSI_A), fallbackMods: UInt32(optionKey))
        register(action: .captureLastArea, spec: config.capture_last_area, fallbackCode: UInt32(kVK_ANSI_L), fallbackMods: UInt32(optionKey))
        register(action: .captureWindowUnderCursor, spec: config.capture_window_under_cursor, fallbackCode: UInt32(kVK_ANSI_Z), fallbackMods: UInt32(optionKey))
        register(action: .pinFromClipboard, spec: config.pin_from_clipboard, fallbackCode: UInt32(kVK_ANSI_S), fallbackMods: UInt32(optionKey))
        register(action: .captureDelayed, spec: config.capture_delayed, fallbackCode: UInt32(kVK_ANSI_D), fallbackMods: UInt32(optionKey))
        register(action: .captureOCR, spec: config.capture_ocr, fallbackCode: UInt32(kVK_ANSI_O), fallbackMods: UInt32(optionKey))
        register(action: .captureRecord, spec: config.capture_record, fallbackCode: UInt32(kVK_ANSI_W), fallbackMods: UInt32(optionKey))
        register(action: .openHistory, spec: config.open_history, fallbackCode: UInt32(kVK_ANSI_H), fallbackMods: UInt32(optionKey))
    }

    private func unregisterAll() {
        for ref in hotKeyRefs {
            if let ref {
                UnregisterEventHotKey(ref)
            }
        }
        hotKeyRefs.removeAll()
    }

    private func register(action: HotkeyAction, spec: String, fallbackCode: UInt32, fallbackMods: UInt32) {
        let parsed = HotkeyManager.parse(spec) ?? (fallbackCode, fallbackMods)
        var hotKeyRef: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: OSType(0x4D534854), id: action.rawValue) // 'MSHT'
        let status = RegisterEventHotKey(parsed.0, parsed.1, hotKeyID, GetApplicationEventTarget(), 0, &hotKeyRef)
        if status == noErr {
            hotKeyRefs.append(hotKeyRef)
        } else {
            NSLog("[myShot] Failed to register hotkey \(spec) (status=\(status))")
        }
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
            case "a": keyCode = UInt32(kVK_ANSI_A)
            case "b": keyCode = UInt32(kVK_ANSI_B)
            case "c": keyCode = UInt32(kVK_ANSI_C)
            case "d": keyCode = UInt32(kVK_ANSI_D)
            case "e": keyCode = UInt32(kVK_ANSI_E)
            case "f": keyCode = UInt32(kVK_ANSI_F)
            case "g": keyCode = UInt32(kVK_ANSI_G)
            case "h": keyCode = UInt32(kVK_ANSI_H)
            case "i": keyCode = UInt32(kVK_ANSI_I)
            case "j": keyCode = UInt32(kVK_ANSI_J)
            case "k": keyCode = UInt32(kVK_ANSI_K)
            case "l": keyCode = UInt32(kVK_ANSI_L)
            case "m": keyCode = UInt32(kVK_ANSI_M)
            case "n": keyCode = UInt32(kVK_ANSI_N)
            case "o": keyCode = UInt32(kVK_ANSI_O)
            case "p": keyCode = UInt32(kVK_ANSI_P)
            case "q": keyCode = UInt32(kVK_ANSI_Q)
            case "r": keyCode = UInt32(kVK_ANSI_R)
            case "s": keyCode = UInt32(kVK_ANSI_S)
            case "t": keyCode = UInt32(kVK_ANSI_T)
            case "u": keyCode = UInt32(kVK_ANSI_U)
            case "v": keyCode = UInt32(kVK_ANSI_V)
            case "w": keyCode = UInt32(kVK_ANSI_W)
            case "x": keyCode = UInt32(kVK_ANSI_X)
            case "y": keyCode = UInt32(kVK_ANSI_Y)
            case "z": keyCode = UInt32(kVK_ANSI_Z)
            case "0": keyCode = UInt32(kVK_ANSI_0)
            case "1": keyCode = UInt32(kVK_ANSI_1)
            case "2": keyCode = UInt32(kVK_ANSI_2)
            case "3": keyCode = UInt32(kVK_ANSI_3)
            case "4": keyCode = UInt32(kVK_ANSI_4)
            case "5": keyCode = UInt32(kVK_ANSI_5)
            case "6": keyCode = UInt32(kVK_ANSI_6)
            case "7": keyCode = UInt32(kVK_ANSI_7)
            case "8": keyCode = UInt32(kVK_ANSI_8)
            case "9": keyCode = UInt32(kVK_ANSI_9)
            default: break
            }
        }
        guard let code = keyCode else { return nil }
        return (code, mods)
    }
}
