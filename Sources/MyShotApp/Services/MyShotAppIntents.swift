import AppIntents
import Foundation

@available(macOS 13.0, *)
struct CaptureAreaAppIntent: AppIntent {
    static var title: LocalizedStringResource = "Capture Area or Window"
    static var description = IntentDescription("Start myShot interactive area and window capture.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AutomationBridge.shared.dispatch(.captureArea(delaySeconds: nil, beautify: false, ocr: false))
        return .result()
    }
}

@available(macOS 13.0, *)
struct CaptureLastAreaAppIntent: AppIntent {
    static var title: LocalizedStringResource = "Capture Last Area"
    static var description = IntentDescription("Re-open myShot capture with the previous selection region.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AutomationBridge.shared.dispatch(.captureLastArea)
        return .result()
    }
}

@available(macOS 13.0, *)
struct CaptureWindowUnderCursorAppIntent: AppIntent {
    static var title: LocalizedStringResource = "Capture Window Under Cursor"
    static var description = IntentDescription("Instantly capture the window beneath the mouse cursor.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AutomationBridge.shared.dispatch(.captureWindowUnderCursor)
        return .result()
    }
}

@available(macOS 13.0, *)
struct CaptureFullScreenAppIntent: AppIntent {
    static var title: LocalizedStringResource = "Capture Full Screen"
    static var description = IntentDescription("Open myShot capture with the whole display under the pointer selected.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AutomationBridge.shared.dispatch(.captureFullScreen)
        return .result()
    }
}

@available(macOS 13.0, *)
struct DelayedCaptureAppIntent: AppIntent {
    static var title: LocalizedStringResource = "Delayed Screenshot"
    static var description = IntentDescription("Start a countdown before capturing the screen with myShot.")
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Delay (Seconds)")
    var seconds: Int?

    @MainActor
    func perform() async throws -> some IntentResult {
        // Same range as myshot://delayed: at least 1 second, at most 60.
        AutomationBridge.shared.dispatch(.delayedCapture(seconds: seconds.map { min(60, max(1, $0)) }))
        return .result()
    }
}

@available(macOS 13.0, *)
struct CaptureOCRAppIntent: AppIntent {
    static var title: LocalizedStringResource = "Capture Text (OCR)"
    static var description = IntentDescription("Select an area of the screen and recognize its text.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AutomationBridge.shared.dispatch(.captureOCR)
        return .result()
    }
}

@available(macOS 13.0, *)
struct ToggleRecordingAppIntent: AppIntent {
    static var title: LocalizedStringResource = "Toggle Screen Recording"
    static var description = IntentDescription("Start or stop myShot screen recording (MP4 / MOV / GIF).")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AutomationBridge.shared.dispatch(.toggleRecording)
        return .result()
    }
}

@available(macOS 13.0, *)
struct PinFromClipboardAppIntent: AppIntent {
    static var title: LocalizedStringResource = "Pin Image from Clipboard"
    static var description = IntentDescription("Float the current clipboard image above all windows.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AutomationBridge.shared.dispatch(.pinFromClipboard)
        return .result()
    }
}

@available(macOS 13.0, *)
struct FrameClipboardImageAppIntent: AppIntent {
    static var title: LocalizedStringResource = "Frame Clipboard Image"
    static var description = IntentDescription("Put the clipboard image in a device frame, as set in myShot Settings.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AutomationBridge.shared.dispatch(.beautifyClipboard)
        return .result()
    }
}

@available(macOS 13.0, *)
struct OpenHistoryGalleryAppIntent: AppIntent {
    static var title: LocalizedStringResource = "Open Screenshot History"
    static var description = IntentDescription("Open myShot screenshot history.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AutomationBridge.shared.dispatch(.openHistory)
        return .result()
    }
}

@available(macOS 13.0, *)
struct MyShotAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CaptureAreaAppIntent(),
            phrases: [
                "Capture area with \(.applicationName)",
                "Take a screenshot with \(.applicationName)"
            ],
            shortTitle: "Capture Area",
            systemImageName: "viewfinder"
        )
        AppShortcut(
            intent: CaptureOCRAppIntent(),
            phrases: [
                "Extract text with \(.applicationName)",
                "OCR screen with \(.applicationName)"
            ],
            shortTitle: "Capture Text",
            systemImageName: "text.viewfinder"
        )
        AppShortcut(
            intent: ToggleRecordingAppIntent(),
            phrases: [
                "Record screen with \(.applicationName)"
            ],
            shortTitle: "Record Screen",
            systemImageName: "record.circle"
        )
        AppShortcut(
            intent: PinFromClipboardAppIntent(),
            phrases: [
                "Pin clipboard with \(.applicationName)"
            ],
            shortTitle: "Pin Clipboard",
            systemImageName: "pin.fill"
        )
        AppShortcut(
            intent: OpenHistoryGalleryAppIntent(),
            phrases: [
                "Open history in \(.applicationName)"
            ],
            shortTitle: "Screenshot History",
            systemImageName: "photo.on.rectangle.angled"
        )
    }
}
