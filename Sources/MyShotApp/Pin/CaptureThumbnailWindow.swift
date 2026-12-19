import AppKit
import AVFoundation
import CoreGraphics
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// Size of the thumbnail inside the floating preview: the capture's shape, fitted into a small box,
/// with a floor so very thin captures stay visible and clickable.
enum CaptureThumbnailGeometry {
    static let maxSize = CGSize(width: 200, height: 130)
    static let minSide: CGFloat = 28

    static func size(imageWidth: Int, imageHeight: Int) -> CGSize {
        let w = CGFloat(max(1, imageWidth))
        let h = CGFloat(max(1, imageHeight))
        let fit = min(maxSize.width / w, maxSize.height / h)
        return CGSize(
            width: max(minSide, (w * fit).rounded()),
            height: max(minSide, (h * fit).rounded())
        )
    }
}

private final class CaptureThumbnailModel: ObservableObject {
    @Published var isHovered = false
}

private struct CaptureThumbnailView: View {
    @ObservedObject var model: CaptureThumbnailModel
    let image: NSImage
    let thumbnailSize: CGSize
    let message: String
    let isSaved: Bool
    let onEdit: (() -> Void)?
    let onPin: (() -> Void)?
    /// Opens the saved file in its default app; set for recordings, which are played rather than edited.
    let onOpen: (() -> Void)?
    /// Opens the recording in the trimming window; set for MP4 and MOV recordings.
    let onTrim: (() -> Void)?
    let onRevealOrSave: () -> Void
    let onClose: () -> Void
    let dragItem: () -> NSItemProvider

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: thumbnailSize.width, height: thumbnailSize.height)
                .background(Color.black.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(Color.primary.opacity(0.14), lineWidth: 1)
                )
                .overlay {
                    if onOpen != nil {
                        Image(systemName: "play.circle.fill")
                            .font(.system(size: 30))
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(Color.white, Color.black.opacity(0.45))
                            .accessibilityHidden(true)
                    }
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
                .onTapGesture { (onOpen ?? onEdit ?? onPin)?() }
                .onDrag(dragItem)
                .help(primaryHelp)
                // A click target with no button of its own: VoiceOver reads it as one and can press it.
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(message)
                .accessibilityHint(primaryHelp)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { (onOpen ?? onEdit ?? onPin)?() }
                .overlay(alignment: .topLeading) {
                    Button(action: onClose) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 16))
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(Color.white, Color.black.opacity(0.6))
                    }
                    .buttonStyle(.plain)
                    .padding(4)
                    .opacity(model.isHovered ? 1 : 0)
                    .iconHelp(L10n.t("关闭", "Close"))
                }

            HStack(spacing: 4) {
                Text(message)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 6)
                if let onOpen {
                    actionButton("play.fill", L10n.t("播放", "Play"), action: onOpen)
                }
                if let onTrim {
                    actionButton("scissors", L10n.t("剪辑头尾", "Trim"), action: onTrim)
                }
                if let onEdit {
                    actionButton("pencil", L10n.t("编辑", "Edit"), action: onEdit)
                }
                if let onPin {
                    actionButton("pin", L10n.t("贴图", "Pin"), action: onPin)
                }
                actionButton(
                    isSaved ? "folder" : "square.and.arrow.down",
                    isSaved ? L10n.t("在访达中显示", "Show in Finder") : L10n.t("保存", "Save"),
                    action: onRevealOrSave
                )
            }
        }
        .padding(8)
        .frame(width: max(thumbnailSize.width, 216) + 16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.primary.opacity(0.12), lineWidth: 1)
        )
    }

    private var primaryHelp: String {
        if onOpen != nil { return L10n.t("点击播放，或拖到其他应用", "Click to play, or drag into another app") }
        if onEdit != nil { return L10n.t("点击编辑，或拖到其他应用", "Click to edit, or drag into another app") }
        return L10n.t("点击贴图，或拖到其他应用", "Click to pin, or drag into another app")
    }

    private func actionButton(_ symbol: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .medium))
                .frame(width: 24, height: 22)
                .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
        }
        .buttonStyle(.plain)
        .iconHelp(title)
    }
}

/// Reports the pointer entering and leaving with its own tracking area, which works while myShot
/// is not the active app (the panel never activates it), and leaves SwiftUI's tracking areas alone.
private final class ThumbnailHostingView<Content: View>: NSHostingView<Content> {
    var onHover: ((Bool) -> Void)?
    private var hoverArea: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverArea { removeTrackingArea(hoverArea) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.activeAlways, .mouseEnteredAndExited, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        hoverArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        onHover?(true)
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        onHover?(false)
    }
}

/// Floating preview in the bottom-right corner after a capture is copied or saved, like the
/// system screenshot thumbnail: drag it into another app, click to edit, pin it, or show it in
/// Finder. It goes away on its own after a few seconds unless the pointer is over it.
final class CaptureThumbnailController {
    private let panel: NSPanel
    private let model = CaptureThumbnailModel()
    private var dismissWorkItem: DispatchWorkItem?
    private var isClosed = false

    private static let afterHoverDuration: TimeInterval = 3

    /// - Parameters:
    ///   - savedURL: the file the capture was saved to, if any; dragged as is and shown in Finder.
    ///   - onEdit: reopens the capture in the editor; nil when it cannot be edited again.
    ///   - onRevealOrSave: shows `savedURL` in Finder, or saves the capture first when it was only copied.
    init(
        image: CGImage,
        scaleFactor: CGFloat,
        message: String,
        savedURL: URL?,
        onEdit: (() -> Void)?,
        onPin: (() -> Void)?,
        onOpen: (() -> Void)? = nil,
        onTrim: (() -> Void)? = nil,
        corner: ThumbnailCorner = .bottomRight,
        visibleDuration: TimeInterval = 6,
        onRevealOrSave: @escaping () -> Void
    ) {
        let sf = max(1, scaleFactor)
        let nsImage = NSImage(cgImage: image, size: NSSize(width: CGFloat(image.width) / sf, height: CGFloat(image.height) / sf))
        let thumbSize = CaptureThumbnailGeometry.size(imageWidth: image.width, imageHeight: image.height)

        panel = NSPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hasShadow = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.becomesKeyOnlyIfNeeded = true
        panel.hidesOnDeactivate = false
        // Never part of a later capture or recording.
        panel.sharingType = .none

        let view = CaptureThumbnailView(
            model: model,
            image: nsImage,
            thumbnailSize: thumbSize,
            message: message,
            isSaved: savedURL != nil,
            onEdit: onEdit.map { edit -> () -> Void in
                { [weak self] in
                    self?.close()
                    edit()
                }
            },
            onPin: onPin.map { pin -> () -> Void in
                { [weak self] in
                    self?.close()
                    pin()
                }
            },
            onOpen: onOpen.map { open -> () -> Void in
                { [weak self] in
                    self?.close()
                    open()
                }
            },
            onTrim: onTrim.map { trim -> () -> Void in
                { [weak self] in
                    self?.close()
                    trim()
                }
            },
            onRevealOrSave: { [weak self] in
                self?.close()
                onRevealOrSave()
            },
            onClose: { [weak self] in self?.close() },
            dragItem: {
                if let url = savedURL ?? Self.temporaryPNG(for: image),
                   let provider = NSItemProvider(contentsOf: url) {
                    return provider
                }
                return NSItemProvider(object: nsImage)
            }
        )
        let hosting = ThumbnailHostingView(rootView: view)
        hosting.onHover = { [weak self] hovering in
            guard let self else { return }
            self.model.isHovered = hovering
            if hovering {
                self.dismissWorkItem?.cancel()
            } else {
                self.scheduleDismiss(after: Self.afterHoverDuration)
            }
        }
        let size = hosting.fittingSize
        let visible = ScreenCaptureService.screenUnderCursor()?.visibleFrame
            ?? NSScreen.main?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1200, height: 800)
        let margin: CGFloat = 16
        let origin: NSPoint
        switch corner {
        case .bottomRight: origin = NSPoint(x: visible.maxX - size.width - margin, y: visible.minY + margin)
        case .bottomLeft: origin = NSPoint(x: visible.minX + margin, y: visible.minY + margin)
        case .topRight: origin = NSPoint(x: visible.maxX - size.width - margin, y: visible.maxY - size.height - margin)
        case .topLeft: origin = NSPoint(x: visible.minX + margin, y: visible.maxY - size.height - margin)
        }
        panel.setFrame(NSRect(origin: origin, size: size), display: false)
        panel.contentView = hosting
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            panel.animator().alphaValue = 1
        }
        // A thumbnail that appears under the pointer gets no "entered" event, so it would fade
        // while being pointed at; it waits like one the pointer moved onto.
        if panel.frame.contains(NSEvent.mouseLocation) {
            model.isHovered = true
        } else {
            scheduleDismiss(after: max(1, visibleDuration))
        }
    }

    func close() {
        guard !isClosed else { return }
        isClosed = true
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

    private func scheduleDismiss(after seconds: TimeInterval) {
        guard !isClosed else { return }
        dismissWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.close()
        }
        dismissWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    /// A copied capture has no file yet; dragging it writes a PNG to a temporary folder, as pins do.
    private static func temporaryPNG(for image: CGImage) -> URL? {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("myShot-drag", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let url = dir.appendingPathComponent("myShot_\(formatter.string(from: Date())).png")
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(dest, image, nil)
        return CGImageDestinationFinalize(dest) ? url : nil
    }
}

/// A still for the thumbnail of a finished recording: the first frame of a GIF, or of a video.
enum RecordingPoster {
    static func image(for url: URL) async -> CGImage? {
        let accessToken = SecurityScopedFolderAccess.shared.beginAccessing(fileURL: url)
        defer { accessToken.release() }
        if url.pathExtension.lowercased() == "gif" {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            return CGImageSourceCreateImageAtIndex(source, 0, nil)
        }
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 800, height: 800)
        return try? await generator.image(at: .zero).image
    }
}
