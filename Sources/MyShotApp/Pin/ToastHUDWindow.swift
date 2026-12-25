import AppKit
import SwiftUI

struct ToastHUDView: View {
    let symbol: String
    let message: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(symbol.hasPrefix("exclamationmark") ? Color.orange : Color.accentColor)
            Text(message)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.primary)
                .lineLimit(2)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().stroke(Color.primary.opacity(0.12), lineWidth: 1))
        .fixedSize()
    }
}

/// Short, click-through confirmation shown near the top of the screen under the cursor,
/// for actions that finish without any other visible UI (copy, save, color pick, failures).
final class ToastHUDController {
    private let panel: NSPanel
    private var dismissWorkItem: DispatchWorkItem?

    /// - Parameter aboveCapture: shown over a capture's overlay, which covers everything else.
    init(
        message: String,
        symbol: String = "checkmark.circle.fill",
        duration: TimeInterval = 1.8,
        aboveCapture: Bool = false
    ) {
        let hosting = NSHostingView(rootView: ToastHUDView(symbol: symbol, message: message))
        let size = hosting.fittingSize
        let screenFrame = ScreenCaptureService.screenUnderCursor()?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1200, height: 800)
        let rect = NSRect(
            x: screenFrame.midX - size.width * 0.5,
            y: screenFrame.maxY - size.height - 48,
            width: size.width,
            height: size.height
        )

        let panel = NSPanel(
            contentRect: rect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = aboveCapture
            ? NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1)
            : .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.hasShadow = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.ignoresMouseEvents = true
        panel.sharingType = .none
        panel.contentView = hosting
        panel.alphaValue = 0
        self.panel = panel

        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.15
            panel.animator().alphaValue = 1
        }

        let work = DispatchWorkItem { [weak self] in
            self?.close()
        }
        dismissWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
    }

    func close() {
        dismissWorkItem?.cancel()
        dismissWorkItem = nil
        let panel = self.panel
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.2
            panel.animator().alphaValue = 0
        }, completionHandler: {
            panel.orderOut(nil)
        })
    }
}
