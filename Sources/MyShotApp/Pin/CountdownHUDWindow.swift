import AppKit
import SwiftUI

final class CountdownHUDState: ObservableObject {
    @Published var secondsLeft: Int
    init(secondsLeft: Int) {
        self.secondsLeft = secondsLeft
    }
}

struct CountdownHUDView: View {
    @ObservedObject var state: CountdownHUDState
    let accentColor: Color
    let subtitle: String?
    let hint: String?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(accentColor.opacity(0.65), lineWidth: 1.5)
                )
            VStack(spacing: 2) {
                Text("\(state.secondsLeft)")
                    .font(.system(size: 50, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary)
                    .contentTransition(.numericText())
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                if let hint {
                    Text(hint)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .padding(.horizontal, 6)
                }
            }
        }
        .frame(width: 118, height: 118)
    }
}

final class CountdownHUDController {
    private let panel: NSPanel
    private let state: CountdownHUDState
    private var timer: Timer?

    init(
        seconds: Int,
        centerIn targetRect: NSRect? = nil,
        accentColor: Color = .accentColor,
        subtitle: String? = nil,
        hint: String? = nil,
        onComplete: @escaping () -> Void
    ) {
        let clamped = max(1, seconds)
        self.state = CountdownHUDState(secondsLeft: clamped)

        let screen = ScreenCaptureService.screenUnderCursor()
        let sf = targetRect ?? screen?.frame ?? NSRect(x: 0, y: 0, width: 1200, height: 800)
        let size = NSSize(width: 118, height: 118)
        let rect = NSRect(x: sf.midX - size.width * 0.5, y: sf.midY - size.height * 0.5, width: size.width, height: size.height)

        let panel = NSPanel(
            contentRect: rect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.hasShadow = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.ignoresMouseEvents = true
        panel.sharingType = .none
        panel.contentView = NSHostingView(rootView: CountdownHUDView(state: state, accentColor: accentColor, subtitle: subtitle, hint: hint))
        self.panel = panel
        panel.orderFrontRegardless()

        let target = Date().addingTimeInterval(TimeInterval(clamped))
        self.timer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            let rem = target.timeIntervalSinceNow
            if rem <= 0 {
                t.invalidate()
                self.panel.orderOut(nil)
                onComplete()
            } else if rem <= 0.14 {
                self.panel.orderOut(nil)
            } else {
                let nextSec = Int(ceil(rem))
                if self.state.secondsLeft != nextSec {
                    self.state.secondsLeft = nextSec
                }
            }
        }
    }

    /// How to call off a delayed capture: its hotkey again, or the menu when it has none. Nil when
    /// neither is there. The countdown itself takes no clicks or keys: they go to the app that is
    /// being made ready for the capture.
    static func cancelHint(hotkey: String, hidesMenuBarIcon: Bool) -> String? {
        if HotkeyManager.parse(hotkey) != nil {
            let keys = HotkeyDisplay.symbols(hotkey)
            return L10n.t("再按 \(keys) 取消", "\(keys) to cancel")
        }
        return hidesMenuBarIcon ? nil : L10n.t("可在菜单栏取消", "Cancel in menu bar")
    }

    func cancel() {
        timer?.invalidate()
        timer = nil
        panel.orderOut(nil)
    }
}
