import AppKit
import CoreGraphics
import SwiftUI

final class PinPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

final class PinControlState: ObservableObject {
    @Published var opacity: Double
    @Published var zoomPercent: Int = 100
    @Published var isHovered: Bool = false

    init(opacity: Double) {
        self.opacity = opacity
    }
}

struct PinHoverBarView: View {
    @ObservedObject var state: PinControlState
    let onOpacityChange: (Double) -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "circle.lefthalf.filled")
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
            Slider(
                value: Binding(
                    get: { state.opacity },
                    set: { newVal in
                        state.opacity = newVal
                        onOpacityChange(newVal)
                    }
                ),
                in: 0.2...1.0
            )
            .controlSize(.mini)
            .frame(width: 78)

            Text("\(state.zoomPercent)%")
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(minWidth: 34, alignment: .trailing)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().stroke(Color.white.opacity(0.2), lineWidth: 0.8))
        .shadow(color: .black.opacity(0.22), radius: 8, y: 3)
        .opacity(state.isHovered ? 1.0 : 0.0)
        .animation(.easeInOut(duration: 0.14), value: state.isHovered)
    }
}

final class PinContentView: NSView {
    let cgImage: CGImage
    let baseScale: CGFloat
    var currentScale: CGFloat
    let state: PinControlState
    let onClose: () -> Void
    let onResize: (NSSize) -> Void

    private var hoverBarHost: NSHostingView<PinHoverBarView>?

    init(
        frame: NSRect,
        cgImage: CGImage,
        baseScale: CGFloat,
        state: PinControlState,
        onClose: @escaping () -> Void,
        onResize: @escaping (NSSize) -> Void
    ) {
        self.cgImage = cgImage
        self.baseScale = baseScale
        self.currentScale = baseScale
        self.state = state
        self.onClose = onClose
        self.onResize = onResize
        super.init(frame: frame)

        let barView = PinHoverBarView(state: state) { [weak self] newOpacity in
            self?.window?.alphaValue = CGFloat(newOpacity)
        }
        let host = NSHostingView(rootView: barView)
        addSubview(host)
        self.hoverBarHost = host
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var acceptsFirstResponder: Bool { true }

    override func layout() {
        super.layout()
        guard let host = hoverBarHost else { return }
        let fit = host.fittingSize
        let x = (bounds.width - fit.width) * 0.5
        let y = bounds.height - fit.height - 8
        host.frame = CGRect(x: x, y: max(4, y), width: fit.width, height: fit.height)
        host.isHidden = bounds.width < 150
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.activeAlways, .mouseEnteredAndExited, .inVisibleRect],
            owner: self,
            userInfo: nil
        ))
    }

    override func mouseEntered(with event: NSEvent) {
        state.isHovered = true
    }

    override func mouseExited(with event: NSEvent) {
        state.isHovered = false
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.interpolationQuality = .high
        ctx.draw(cgImage, in: bounds)
    }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            onClose()
            return
        }
        window?.performDrag(with: event)
    }

    override func rightMouseDown(with event: NSEvent) {
        let menu = NSMenu()
        let resetItem = NSMenuItem(title: L10n.t("重置 1:1 大小", "Reset to 100%"), action: #selector(resetSize), keyEquivalent: "")
        resetItem.target = self
        menu.addItem(resetItem)

        let copyItem = NSMenuItem(title: L10n.t("复制图片", "Copy Image"), action: #selector(copyImage), keyEquivalent: "")
        copyItem.target = self
        menu.addItem(copyItem)

        menu.addItem(.separator())

        let closeItem = NSMenuItem(title: L10n.t("关闭贴图 (双击 / Esc)", "Close Pin (Double-Click / Esc)"), action: #selector(closePin), keyEquivalent: "")
        closeItem.target = self
        menu.addItem(closeItem)

        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            onClose()
            return
        }
        super.keyDown(with: event)
    }

    override func scrollWheel(with event: NSEvent) {
        let dy = event.scrollingDeltaY
        guard abs(dy) > 0.2 else { return }

        if event.modifierFlags.contains(.command) {
            let next = max(0.2, min(1.0, state.opacity + Double(dy) * 0.004))
            state.opacity = next
            window?.alphaValue = CGFloat(next)
        } else {
            let factor = max(0.85, min(1.15, 1.0 + dy * 0.004))
            let nextScale = max(baseScale * 0.25, min(baseScale * 4.0, currentScale * factor))
            if abs(nextScale - currentScale) > 1e-4 {
                currentScale = nextScale
                state.zoomPercent = Int(((currentScale / baseScale) * 100.0).rounded())
                let newSize = NSSize(
                    width: max(80, CGFloat(cgImage.width) * currentScale),
                    height: max(80, CGFloat(cgImage.height) * currentScale)
                )
                onResize(newSize)
            }
        }
    }

    @objc private func resetSize() {
        currentScale = baseScale
        state.zoomPercent = 100
        let newSize = NSSize(
            width: max(80, CGFloat(cgImage.width) * baseScale),
            height: max(80, CGFloat(cgImage.height) * baseScale)
        )
        onResize(newSize)
    }

    @objc private func copyImage() {
        ClipboardService.copyImage(cgImage, scaleFactor: 1.0 / baseScale)
    }

    @objc private func closePin() {
        onClose()
    }
}

final class PinWindowController {
    let id: UUID = UUID()
    private let panel: PinPanel

    init(cgImage: CGImage, targetDisplayID: CGDirectDisplayID? = nil, defaultOpacity: Float, onClose: @escaping (UUID) -> Void) {
        let screen: NSScreen?
        if let targetID = targetDisplayID {
            screen = NSScreen.screens.first(where: { ScreenCaptureService.displayID(for: $0) == targetID })
                ?? ScreenCaptureService.screenUnderCursor()
        } else {
            screen = ScreenCaptureService.screenUnderCursor()
        }
        let scale = screen?.backingScaleFactor ?? 2.0
        let baseScale = 1.0 / scale
        let logicalSize = NSSize(
            width: max(80, CGFloat(cgImage.width) * baseScale),
            height: max(80, CGFloat(cgImage.height) * baseScale)
        )

        let screenFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1200, height: 800)
        let origin = NSPoint(
            x: screenFrame.midX - logicalSize.width * 0.5,
            y: screenFrame.midY - logicalSize.height * 0.5
        )

        let panel = PinPanel(
            contentRect: NSRect(origin: origin, size: logicalSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hasShadow = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.alphaValue = CGFloat(max(0.2, min(1.0, defaultOpacity)))
        self.panel = panel

        let pinID = self.id
        let state = PinControlState(opacity: Double(max(0.2, min(1.0, defaultOpacity))))
        let contentView = PinContentView(
            frame: NSRect(origin: .zero, size: logicalSize),
            cgImage: cgImage,
            baseScale: baseScale,
            state: state,
            onClose: { [weak panel] in
                panel?.orderOut(nil)
                onClose(pinID)
            },
            onResize: { [weak panel] newSize in
                guard let panel else { return }
                let old = panel.frame
                let nextOrigin = NSPoint(
                    x: old.midX - newSize.width * 0.5,
                    y: old.midY - newSize.height * 0.5
                )
                panel.setFrame(NSRect(origin: nextOrigin, size: newSize), display: true)
            }
        )
        panel.contentView = contentView
        panel.orderFrontRegardless()
    }

    func close() {
        panel.orderOut(nil)
    }
}
