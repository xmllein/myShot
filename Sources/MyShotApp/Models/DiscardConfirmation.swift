import Foundation

/// What would throw unsaved work away. Each is asked about once, and goes ahead when it is done
/// again while the note saying so is still up.
enum DiscardReason: Equatable {
    case escape, closeButton, scrollCapture, record, recognizeText, openLink, newCapture, quit

    /// - Parameter count: how many annotations would be lost; nil for changes made to an image
    ///   that is being edited again.
    func message(count: Int?) -> String {
        let zh = count.map { "\($0) 处标注" } ?? "这次的修改"
        let en = count.map { $0 == 1 ? "1 annotation" : "\($0) annotations" } ?? "your changes"
        switch self {
        case .escape:
            return L10n.t("再按一次 Esc 放弃\(count == nil ? "" : " ")\(zh)", "Press Esc again to discard \(en)")
        case .closeButton:
            return L10n.t("再点一次 ✕ 放弃\(count == nil ? "" : " ")\(zh)", "Click ✕ again to discard \(en)")
        case .scrollCapture:
            return L10n.t("长截图会放弃\(zh)，再按一次继续", "Scrolling capture discards \(en). Press again to go on")
        case .record:
            return L10n.t("录屏会放弃\(zh)，再按一次继续", "Recording discards \(en). Press again to go on")
        case .recognizeText:
            return L10n.t("识别文字会放弃\(zh)，再按一次继续", "Recognizing text discards \(en). Press again to go on")
        case .openLink:
            return L10n.t("打开链接会放弃\(zh)，再点一次继续", "Opening the link discards \(en). Click again to go on")
        case .newCapture:
            return L10n.t("重新截图会放弃\(zh)，再截一次继续", "A new capture discards \(en). Capture again to go on")
        case .quit:
            return L10n.t("退出会放弃\(zh)，再退出一次继续", "Quitting discards \(en). Quit again to go on")
        }
    }

    /// The same for a scrolling capture, short enough for its control bar.
    var scrollCaptureMessage: String {
        switch self {
        case .escape: return L10n.t("再按一次 Esc 放弃", "Esc again to discard")
        case .quit: return L10n.t("再退出一次放弃", "Quit again to discard")
        case .newCapture: return L10n.t("再截一次放弃", "Capture again to discard")
        default: return L10n.t("再点一次 ✕ 放弃", "✕ again to discard")
        }
    }
}

/// Lets something that loses work go ahead only when it is asked for twice within a few seconds.
struct DiscardConfirmation {
    /// As long as the warning note stays up, so the note and the second press agree.
    static let interval: TimeInterval = 4.0

    private var asked: (reason: DiscardReason, time: TimeInterval)?

    /// True for the second request in a row for the same reason. Esc and ✕ count as the same;
    /// a different one asks anew, since it says something else about what happens next.
    mutating func confirms(_ reason: DiscardReason, now: TimeInterval = ProcessInfo.processInfo.systemUptime) -> Bool {
        let kind: DiscardReason = reason == .closeButton ? .escape : reason
        if let asked, asked.reason == kind, now - asked.time <= Self.interval {
            self.asked = nil
            return true
        }
        asked = (kind, now)
        return false
    }

    mutating func reset() {
        asked = nil
    }
}
