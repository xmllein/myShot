import AppKit
import AVFoundation
import AVKit

/// Lets the trimming and export callbacks, which may be @Sendable, reach the controller without
/// capturing it. They are delivered to the main queue, the only place the controller is used.
private final class TrimCallbackBox: @unchecked Sendable {
    weak var controller: RecordingTrimWindowController?
    var export: AVAssetExportSession?

    init(_ controller: RecordingTrimWindowController) {
        self.controller = controller
    }
}

/// Cuts the start and end off a finished MP4 or MOV recording with the system's trimming
/// controls (the ones QuickTime Player uses). The trimmed video replaces the file, and the
/// untrimmed original goes to the Trash, so it can be put back.
final class RecordingTrimWindowController: NSObject, NSWindowDelegate {
    enum Outcome {
        /// `originalInTrash` is false on a volume without a Trash, where the file was replaced in place.
        case trimmed(URL, originalInTrash: Bool)
        case cancelled
        case failed(String)
    }

    /// Recordings that can be trimmed: the video formats AVFoundation plays. GIF cannot.
    static func canTrim(_ url: URL) -> Bool {
        ["mp4", "mov"].contains(url.pathExtension.lowercased())
    }

    let url: URL
    private let folderAccessToken: ScopedFolderAccessToken
    private let window: NSWindow
    private let playerView = AVPlayerView()
    private let onDone: (Outcome) -> Void
    private var isFinished = false
    /// The trimmed file is being written.
    private(set) var isExporting = false
    private var currentExport: AVAssetExportSession?

    /// How long quitting waits for the trimmed file. With the few seconds it takes to give up, no
    /// longer than for a recording, so a newly opened myShot still waits for this one to quit.
    static let quitAllowance: TimeInterval = 55

    init(url: URL, onDone: @escaping (Outcome) -> Void) {
        self.url = url
        self.folderAccessToken = SecurityScopedFolderAccess.shared.beginAccessing(fileURL: url)
        self.onDone = onDone
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 480),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        super.init()
        window.title = L10n.t("剪辑录屏：\(url.lastPathComponent)", "Trim Recording: \(url.lastPathComponent)")
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 480, height: 320)
        window.delegate = self
        playerView.controlsStyle = .inline
        playerView.player = AVPlayer(url: url)
        window.contentView = playerView
    }

    func bringToFront() {
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// - Parameter steps: how many other trimming windows are open; this one is set off from them.
    func show(cascadedBy steps: Int) {
        window.center()
        if steps > 0 {
            let offset = CGFloat(min(steps, 6)) * 26
            window.setFrameOrigin(NSPoint(x: window.frame.minX + offset, y: window.frame.minY - offset))
        }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        beginTrimmingWhenReady(attempt: 0)
    }

    /// The trimming controls can only start once the video is ready to play; checked for up to 5 s.
    private func beginTrimmingWhenReady(attempt: Int) {
        guard !isFinished else { return }
        if playerView.canBeginTrimming {
            beginTrimming()
        } else if attempt < 50 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                self?.beginTrimmingWhenReady(attempt: attempt + 1)
            }
        } else {
            finish(.failed(L10n.t("无法打开这段录屏进行剪辑", "This recording can’t be opened for trimming")))
        }
    }

    private func beginTrimming() {
        let box = TrimCallbackBox(self)
        playerView.beginTrimming { result in
            let accepted = result == .okButton
            DispatchQueue.main.async {
                guard let controller = box.controller else { return }
                if accepted {
                    controller.exportTrimmedRange()
                } else {
                    controller.finish(.cancelled)
                }
            }
        }
    }

    /// The part kept: AVPlayerView marks it with the item's reverse and forward end times.
    private func keptRange(of item: AVPlayerItem) -> CMTimeRange? {
        let duration = item.duration
        let start = item.reversePlaybackEndTime.isValid ? item.reversePlaybackEndTime : .zero
        let end = item.forwardPlaybackEndTime.isValid ? item.forwardPlaybackEndTime : duration
        guard start.isValid, end.isValid, CMTimeCompare(end, start) > 0 else { return nil }
        return CMTimeRange(start: start, end: end)
    }

    private func exportTrimmedRange() {
        guard let item = playerView.player?.currentItem, let range = keptRange(of: item) else {
            finish(.failed(L10n.t("剪辑后没有剩下内容", "Nothing is left after trimming")))
            return
        }
        // Nothing was cut: leave the file as it is.
        if CMTimeCompare(range.start, .zero) <= 0,
           item.duration.isValid,
           CMTimeCompare(range.end, item.duration) >= 0 {
            finish(.cancelled)
            return
        }
        playerView.player?.pause()

        // Re-encoded rather than passed through, so the cut lands on the chosen frame instead of
        // the nearest keyframe.
        let asset = AVURLAsset(url: url)
        guard let export = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHighestQuality) else {
            finish(.failed(L10n.t("无法剪辑这段录屏", "This recording can’t be trimmed")))
            return
        }
        let ext = url.pathExtension.lowercased()
        let temporaryURL = url.deletingLastPathComponent()
            .appendingPathComponent(".\(url.deletingPathExtension().lastPathComponent)-trim-\(UUID().uuidString).\(ext)")
        export.outputURL = temporaryURL
        export.outputFileType = ext == "mov" ? .mov : .mp4
        export.timeRange = range

        isExporting = true
        window.title = L10n.t("正在保存剪辑…", "Saving the trimmed recording…")
        playerView.isHidden = true
        let progress = NSProgressIndicator()
        progress.style = .spinning
        progress.startAnimation(nil)
        let container = NSView()
        container.addSubview(progress)
        progress.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            progress.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            progress.centerYAnchor.constraint(equalTo: container.centerYAnchor),
        ])
        window.contentView = container

        let box = TrimCallbackBox(self)
        box.export = export
        currentExport = export
        export.exportAsynchronously {
            let completed = box.export?.status == .completed
            let reason = box.export?.error?.localizedDescription
            DispatchQueue.main.async {
                box.export = nil
                box.controller?.finishExport(completed: completed, reason: reason, temporaryURL: temporaryURL)
            }
        }
    }

    /// Gives up writing the trimmed file. Ends as a failed trim: the unfinished file is removed
    /// and the original stays as it is.
    func cancelExport() {
        currentExport?.cancelExport()
    }

    private func finishExport(completed: Bool, reason: String?, temporaryURL: URL) {
        isExporting = false
        currentExport = nil
        guard completed else {
            try? FileManager.default.removeItem(at: temporaryURL)
            finish(.failed(L10n.t(
                "剪辑失败：\(reason ?? "未知错误")",
                "Trimming failed: \(reason ?? "unknown error")"
            )))
            return
        }
        // Let go of the file before replacing it.
        playerView.player = nil
        let files = FileManager.default
        do {
            var trashedURL: NSURL?
            if (try? files.trashItem(at: url, resultingItemURL: &trashedURL)) != nil {
                do {
                    try files.moveItem(at: temporaryURL, to: url)
                } catch {
                    // Put the original back rather than leave nothing at its place.
                    if let trashed = trashedURL as URL? {
                        try? files.moveItem(at: trashed, to: url)
                    }
                    throw error
                }
                finish(.trimmed(url, originalInTrash: true))
            } else {
                // Some volumes have no Trash: replace the file in place instead.
                _ = try files.replaceItemAt(url, withItemAt: temporaryURL)
                finish(.trimmed(url, originalInTrash: false))
            }
        } catch {
            try? FileManager.default.removeItem(at: temporaryURL)
            finish(.failed(L10n.t(
                "无法替换原文件：\(error.localizedDescription)",
                "Couldn’t replace the original file: \(error.localizedDescription)"
            )))
        }
    }

    private func finish(_ outcome: Outcome) {
        guard !isFinished else { return }
        isFinished = true
        playerView.player?.pause()
        playerView.player = nil
        folderAccessToken.release()
        window.delegate = nil
        window.close()
        onDone(outcome)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        // Closing while the trimmed file is being written would leave a half-written file behind.
        !isExporting
    }

    func windowWillClose(_ notification: Notification) {
        finish(.cancelled)
    }
}
