import AppKit
import Quartz
import SwiftUI

/// Feeds the system Quick Look panel with history images (Space in the history window, like Finder).
final class HistoryQuickLook: NSObject, QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    static let shared = HistoryQuickLook()

    private var urls: [URL] = []
    private var onArrowKey: ((UInt16) -> Void)?

    /// Opens the panel on `urls`, or closes it when it is already open (Space toggles, as in Finder).
    /// - Parameter onArrowKey: called with the key code of an arrow key pressed in the panel while
    ///   it shows a single image, to move the selection in the gallery.
    func toggle(urls: [URL], startingAt index: Int = 0, onArrowKey: ((UInt16) -> Void)? = nil) {
        guard let panel = QLPreviewPanel.shared() else { return }
        if QLPreviewPanel.sharedPreviewPanelExists(), panel.isVisible {
            panel.orderOut(nil)
            return
        }
        guard !urls.isEmpty else { return }
        self.urls = urls
        self.onArrowKey = onArrowKey
        // Showing the panel makes it find its controller (the key window) and adopt this data source.
        panel.makeKeyAndOrderFront(nil)
        panel.reloadData()
        panel.currentPreviewItemIndex = max(0, min(index, urls.count - 1))
    }

    /// Follows the selection while the panel is open, so arrow keys in the gallery change the preview.
    func updateIfVisible(urls: [URL], index: Int = 0) {
        guard QLPreviewPanel.sharedPreviewPanelExists(),
              let panel = QLPreviewPanel.shared(),
              panel.isVisible,
              !urls.isEmpty else { return }
        self.urls = urls
        panel.reloadData()
        panel.currentPreviewItemIndex = max(0, min(index, urls.count - 1))
    }

    /// The panel is the key window once it is open, so the gallery no longer sees the keys. With
    /// several images the panel moves between them itself.
    func previewPanel(_ panel: QLPreviewPanel!, handle event: NSEvent!) -> Bool {
        guard let event, event.type == .keyDown, urls.count == 1, let onArrowKey,
              (123...126).contains(event.keyCode),
              event.modifierFlags.isDisjoint(with: [.command, .option, .control, .shift]) else { return false }
        onArrowKey(event.keyCode)
        return true
    }

    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        urls.count
    }

    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem! {
        guard urls.indices.contains(index) else { return nil }
        return urls[index] as NSURL
    }
}

/// Window that takes control of the Quick Look panel while it is key; used for the history window.
final class QuickLookHostWindow: NSWindow {
    override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool {
        true
    }

    override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) {
        panel.dataSource = HistoryQuickLook.shared
        panel.delegate = HistoryQuickLook.shared
    }

    override func endPreviewPanelControl(_ panel: QLPreviewPanel!) {
        panel.dataSource = nil
        panel.delegate = nil
    }
}

/// Sends key presses in its window to `handler` (macOS 13 has no `onKeyPress`).
/// Keys typed into a text field are left alone, so the search box keeps working.
struct WindowKeyMonitor: NSViewRepresentable {
    /// Returns true when the key was handled and should not go any further.
    let handler: (NSEvent) -> Bool

    func makeNSView(context: Context) -> MonitorView {
        let view = MonitorView()
        view.handler = handler
        return view
    }

    func updateNSView(_ nsView: MonitorView, context: Context) {
        nsView.handler = handler
    }

    final class MonitorView: NSView {
        var handler: ((NSEvent) -> Bool)?
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self,
                      let window = self.window,
                      event.window === window,
                      !(window.firstResponder is NSText) else {
                    return event
                }
                return self.handler?(event) == true ? nil : event
            }
        }

        deinit {
            if let monitor {
                NSEvent.removeMonitor(monitor)
            }
        }
    }
}
