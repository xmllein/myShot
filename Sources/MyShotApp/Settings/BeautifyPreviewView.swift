import AppKit
import SwiftUI

/// The top of the Beautify page: a sample window run through the same export as a real capture,
/// once as a plain window capture (corners, shadow, watermark) and once in the chosen device
/// frame and backdrop, so each setting can be seen without taking a capture.
struct BeautifyPreviewView: View {
    let config: AppConfigModel
    let isEnglish: Bool

    @State private var plain: NSImage?
    @State private var framed: NSImage?

    private static let previewHeight: CGFloat = 132

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            previewTile(plain, title: L10n.t("窗口截图", "Window capture", isEnglish: isEnglish))
            previewTile(
                framed,
                title: config.beautify_frame_style == .none
                    ? L10n.t("背景", "Backdrop", isEnglish: isEnglish)
                    : L10n.t("加外壳", "With frame", isEnglish: isEnglish)
            )
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
        // Rendered on the main actor after a short pause, so dragging a slider redraws once it
        // settles rather than on every step.
        .task(id: config) {
            try? await Task.sleep(nanoseconds: 120_000_000)
            guard !Task.isCancelled else { return }
            render()
        }
    }

    private func previewTile(_ image: NSImage?, title: String) -> some View {
        VStack(spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(0.05))
                if let image {
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .padding(8)
                } else {
                    ProgressView()
                        .controlSize(.small)
                }
            }
            .frame(height: Self.previewHeight)
            .frame(maxWidth: .infinity)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(L10n.t("预览：\(title)", "Preview: \(title)", isEnglish: isEnglish))
    }

    private func render() {
        guard let sample = Self.sampleImage else { return }
        let crop = CGRect(x: 0, y: 0, width: sample.width, height: sample.height)
        let scale = Float(Self.sampleScale)
        let plainImage = ImageExportEngine.renderExport(
            source: sample,
            cropPx: crop,
            annotations: [],
            scale: scale,
            config: config,
            beautifyOverride: false,
            isWindowCapture: true
        )
        let framedImage = ImageExportEngine.renderExport(
            source: sample,
            cropPx: crop,
            annotations: [],
            scale: scale,
            config: config,
            beautifyOverride: true,
            isWindowCapture: true
        )
        plain = plainImage.map { Self.nsImage($0) }
        framed = framedImage.map { Self.nsImage($0) }
    }

    private static func nsImage(_ image: CGImage) -> NSImage {
        NSImage(cgImage: image, size: NSSize(
            width: CGFloat(image.width) / sampleScale,
            height: CGFloat(image.height) / sampleScale
        ))
    }

    /// Pixels per point of the sample, as on a Retina display.
    private static let sampleScale: CGFloat = 2

    /// A plain app window: title bar, sidebar, and a few lines of "text", drawn once.
    private static let sampleImage: CGImage? = {
        let scale = BeautifyPreviewView.sampleScale
        let width = Int(320 * scale)
        let height = Int(200 * scale)
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        // Drawn in points with a top-left origin.
        ctx.translateBy(x: 0, y: CGFloat(height))
        ctx.scaleBy(x: scale, y: -scale)

        func fill(_ rect: CGRect, _ gray: CGFloat, radius: CGFloat = 0) {
            ctx.setFillColor(CGColor(gray: gray, alpha: 1))
            ctx.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
            ctx.fillPath()
        }

        fill(CGRect(x: 0, y: 0, width: 320, height: 200), 0.98)
        // Title bar and its three buttons.
        fill(CGRect(x: 0, y: 0, width: 320, height: 26), 0.92)
        let buttons: [(CGFloat, CGFloat, CGFloat)] = [(1, 0.37, 0.34), (1, 0.74, 0.18), (0.16, 0.79, 0.25)]
        for (index, rgb) in buttons.enumerated() {
            ctx.setFillColor(CGColor(red: rgb.0, green: rgb.1, blue: rgb.2, alpha: 1))
            ctx.fillEllipse(in: CGRect(x: 10 + CGFloat(index) * 16, y: 8, width: 10, height: 10))
        }
        // Sidebar.
        fill(CGRect(x: 0, y: 26, width: 84, height: 174), 0.94)
        for row in 0..<5 {
            fill(CGRect(x: 12, y: 40 + CGFloat(row) * 20, width: row == 0 ? 56 : 44, height: 8), row == 0 ? 0.72 : 0.82, radius: 4)
        }
        // Content: a heading, an accent block, and lines of text.
        fill(CGRect(x: 100, y: 40, width: 120, height: 12), 0.30, radius: 6)
        ctx.setFillColor(CGColor(red: 0.22, green: 0.55, blue: 1, alpha: 1))
        ctx.addPath(CGPath(roundedRect: CGRect(x: 100, y: 64, width: 204, height: 52), cornerWidth: 8, cornerHeight: 8, transform: nil))
        ctx.fillPath()
        for line in 0..<4 {
            let lineWidth: CGFloat = line == 3 ? 120 : 204
            fill(CGRect(x: 100, y: 130 + CGFloat(line) * 16, width: lineWidth, height: 7), 0.84, radius: 3.5)
        }
        return ctx.makeImage()
    }()
}
