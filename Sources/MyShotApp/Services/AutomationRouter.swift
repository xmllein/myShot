import Foundation

enum AutomationAction: Equatable {
    case captureArea(delaySeconds: Int?, beautify: Bool, ocr: Bool)
    case captureLastArea
    case captureWindowUnderCursor
    case captureFullScreen
    case delayedCapture(seconds: Int?)
    case captureOCR
    case toggleRecording
    case pinFromClipboard
    case beautifyClipboard
    case openHistory
    case openPreferences(tab: String?)
    case openSaveDir
    case checkForUpdates
}

struct AutomationEndpointDoc: Identifiable {
    let id: String
    let url: String
    let zhTitle: String
    let enTitle: String
}

enum AutomationRouter {
    static let scheme = "myshot"

    static let documentedEndpoints: [AutomationEndpointDoc] = [
        AutomationEndpointDoc(id: "capture", url: "myshot://capture", zhTitle: "截图", enTitle: "Capture"),
        AutomationEndpointDoc(id: "capture-last", url: "myshot://capture-last", zhTitle: "截取上次区域", enTitle: "Capture Last Area"),
        AutomationEndpointDoc(id: "capture-window", url: "myshot://capture-window", zhTitle: "截取光标下窗口", enTitle: "Capture Window Under Cursor"),
        AutomationEndpointDoc(id: "capture-fullscreen", url: "myshot://capture-fullscreen", zhTitle: "全屏截图", enTitle: "Capture Full Screen"),
        AutomationEndpointDoc(id: "ocr", url: "myshot://ocr", zhTitle: "识别文字", enTitle: "Recognize Text"),
        AutomationEndpointDoc(id: "record", url: "myshot://record", zhTitle: "开始 / 停止录屏", enTitle: "Start / Stop Recording"),
        AutomationEndpointDoc(id: "pin", url: "myshot://pin", zhTitle: "从剪贴板贴图", enTitle: "Pin from Clipboard"),
        AutomationEndpointDoc(id: "delayed", url: "myshot://delayed?seconds=3", zhTitle: "延时截图", enTitle: "Delayed Capture"),
        AutomationEndpointDoc(id: "beautify", url: "myshot://beautify", zhTitle: "给剪贴板图片加壳", enTitle: "Frame Clipboard Image"),
        AutomationEndpointDoc(id: "history", url: "myshot://history", zhTitle: "截图历史", enTitle: "History")
    ]

    static func parse(url: URL) -> AutomationAction? {
        guard let urlScheme = url.scheme?.lowercased(), urlScheme == scheme else {
            return nil
        }

        let hostRoute = url.host?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        let pathRoute = url.pathComponents
            .filter { $0 != "/" && !$0.isEmpty }
            .first?
            .lowercased() ?? ""
        let route = hostRoute.isEmpty ? pathRoute : hostRoute
        guard !route.isEmpty else { return nil }

        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let queryItems = components?.queryItems ?? []
        func queryValue(_ name: String) -> String? {
            queryItems.first(where: { $0.name.lowercased() == name.lowercased() })?.value
        }
        func boolQuery(_ name: String) -> Bool {
            guard let raw = queryValue(name)?.lowercased() else { return false }
            return raw == "1" || raw == "true" || raw == "yes"
        }
        func intQuery(_ name: String) -> Int? {
            guard let raw = queryValue(name), let value = Int(raw), value >= 0 else { return nil }
            return min(value, 60)
        }

        switch route {
        case "capture", "area":
            let delay = intQuery("delay") ?? intQuery("seconds")
            return .captureArea(delaySeconds: delay, beautify: boolQuery("beautify"), ocr: boolQuery("ocr"))
        case "capture-last", "last":
            return .captureLastArea
        case "capture-window", "window":
            return .captureWindowUnderCursor
        case "capture-fullscreen", "capture-full-screen", "fullscreen", "full-screen", "screen":
            return .captureFullScreen
        case "delayed", "delay":
            let secs = intQuery("seconds") ?? intQuery("delay")
            return .delayedCapture(seconds: secs)
        case "ocr":
            return .captureOCR
        case "record", "recording":
            return .toggleRecording
        case "pin":
            return .pinFromClipboard
        case "beautify":
            if queryValue("mode")?.lowercased() == "capture" {
                return .captureArea(delaySeconds: intQuery("delay"), beautify: true, ocr: false)
            }
            return .beautifyClipboard
        case "history":
            return .openHistory
        case "preferences", "settings":
            return .openPreferences(tab: queryValue("tab"))
        case "open-save-dir", "save-dir", "folder":
            return .openSaveDir
        case "check-updates", "updates":
            return AppDistribution.supportsInAppUpdateChecks ? .checkForUpdates : nil
        default:
            return nil
        }
    }
}

final class AutomationBridge {
    static let shared = AutomationBridge()
    private var handler: ((AutomationAction) -> Void)?
    private var pendingActions: [AutomationAction] = []

    func register(handler: @escaping (AutomationAction) -> Void) {
        let work = {
            self.handler = handler
            if !self.pendingActions.isEmpty {
                let queued = self.pendingActions
                self.pendingActions.removeAll()
                for action in queued {
                    handler(action)
                }
            }
        }
        if Thread.isMainThread {
            work()
        } else {
            DispatchQueue.main.async(execute: work)
        }
    }

    func dispatch(_ action: AutomationAction) {
        let work = {
            if let handler = self.handler {
                handler(action)
            } else {
                self.pendingActions.append(action)
            }
        }
        if Thread.isMainThread {
            work()
        } else {
            DispatchQueue.main.async(execute: work)
        }
    }
}
