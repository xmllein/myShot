import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum HistoryActionKind: String, Codable, CaseIterable {
    case copy
    case save
    case pin
    case beautify
    case scroll
    case window

    func displayName(isEnglish: Bool) -> String {
        switch self {
        case .copy: return L10n.t("已复制", "Copied", isEnglish: isEnglish)
        case .save: return L10n.t("已保存", "Saved", isEnglish: isEnglish)
        case .pin: return L10n.t("贴图", "Pinned", isEnglish: isEnglish)
        case .beautify: return L10n.t("带壳美化", "Beautified", isEnglish: isEnglish)
        case .scroll: return L10n.t("长截图", "Scrolling", isEnglish: isEnglish)
        case .window: return L10n.t("窗口截图", "Window", isEnglish: isEnglish)
        }
    }

    var symbol: String {
        switch self {
        case .copy: return "doc.on.doc"
        case .save: return "square.and.arrow.down"
        case .pin: return "pin.fill"
        case .beautify: return "sparkles"
        case .scroll: return "arrow.up.and.down.square"
        case .window: return "macwindow"
        }
    }
}

enum HistoryFilter: String, CaseIterable, Identifiable {
    case all
    case saved
    case pinned
    case annotated

    var id: String { rawValue }

    func displayName(isEnglish: Bool) -> String {
        switch self {
        case .all: return L10n.t("全部", "All", isEnglish: isEnglish)
        case .saved: return L10n.t("已保存", "Saved", isEnglish: isEnglish)
        case .pinned: return L10n.t("贴图", "Pinned", isEnglish: isEnglish)
        case .annotated: return L10n.t("含标注", "Annotated", isEnglish: isEnglish)
        }
    }
}

struct ScreenshotHistoryItem: Codable, Identifiable {
    let id: UUID
    let createdAt: Date
    let width: Int
    let height: Int
    let scaleFactor: Double
    let sourceAppName: String
    let actionKind: HistoryActionKind
    var savedFilePath: String?
    let imageFileName: String
    let rawImageFileName: String?
    let annotations: [AnnotationItem]
    var note: String

    var dimensionText: String {
        "\(width) × \(height)"
    }

    var hasAnnotations: Bool {
        !annotations.isEmpty
    }

    func matches(query: String, filter: HistoryFilter) -> Bool {
        switch filter {
        case .all: break
        case .saved:
            guard actionKind == .save || savedFilePath != nil else { return false }
        case .pinned:
            guard actionKind == .pin else { return false }
        case .annotated:
            guard !annotations.isEmpty else { return false }
        }

        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return true }

        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd HH:mm"
        let dateStr = fmt.string(from: createdAt).lowercased()

        let fileName = savedFilePath.map { URL(fileURLWithPath: $0).lastPathComponent.lowercased() } ?? ""
        let haystacks = [
            sourceAppName.lowercased(),
            note.lowercased(),
            fileName,
            "\(width)x\(height)",
            "\(width)×\(height)",
            dateStr,
            actionKind.rawValue,
            actionKind.displayName(isEnglish: false).lowercased(),
            actionKind.displayName(isEnglish: true).lowercased()
        ]
        return haystacks.contains(where: { $0.contains(trimmed) })
    }
}

final class ScreenshotHistoryStore: ObservableObject {
    @Published private(set) var items: [ScreenshotHistoryItem] = []
    @Published private(set) var totalBytes: UInt64 = 0

    let directoryURL: URL
    private let indexURL: URL
    private let thumbnailCache = NSCache<NSUUID, NSImage>()
    private let ioQueue = DispatchQueue(label: "io.myshot.history.io", qos: .utility)

    init(directoryURL: URL? = nil) {
        let dir = directoryURL ?? ScreenshotHistoryStore.defaultDirectoryURL()
        self.directoryURL = dir
        self.indexURL = dir.appendingPathComponent("history.json")
        self.thumbnailCache.countLimit = 120
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        loadFromDisk()
    }

    static func defaultDirectoryURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config")
        return base
            .appendingPathComponent("io.myshot.myShot", isDirectory: true)
            .appendingPathComponent("history", isDirectory: true)
    }

    func filteredItems(query: String, filter: HistoryFilter) -> [ScreenshotHistoryItem] {
        items.filter { $0.matches(query: query, filter: filter) }
    }

    @discardableResult
    func record(
        image: CGImage,
        rawImage: CGImage? = nil,
        annotations: [AnnotationItem] = [],
        scaleFactor: CGFloat = 2.0,
        actionKind: HistoryActionKind,
        sourceAppName: String? = nil,
        savedFilePath: String? = nil,
        maxItems: Int = 200
    ) -> ScreenshotHistoryItem? {
        let id = UUID()
        let imgFile = "\(id.uuidString).png"
        let imgURL = directoryURL.appendingPathComponent(imgFile)
        guard writePNG(image, to: imgURL) else { return nil }

        // A mosaic (manual or smart redaction) hides content on purpose: keeping the un-redacted raw
        // image would leak it to disk. Store such captures flattened, without raw image or annotations.
        let isRedacted = Self.containsRedaction(annotations)
        let storedAnnotations = isRedacted ? [] : annotations

        var rawFile: String? = nil
        if !isRedacted, let raw = rawImage {
            let candidate = "\(id.uuidString)_raw.png"
            let rawURL = directoryURL.appendingPathComponent(candidate)
            if writePNG(raw, to: rawURL) {
                rawFile = candidate
            }
        }

        let resolvedApp = sourceAppName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let item = ScreenshotHistoryItem(
            id: id,
            createdAt: Date(),
            width: image.width,
            height: image.height,
            scaleFactor: Double(max(1.0, scaleFactor)),
            sourceAppName: (resolvedApp?.isEmpty == false) ? resolvedApp! : "Desktop",
            actionKind: actionKind,
            savedFilePath: savedFilePath,
            imageFileName: imgFile,
            rawImageFileName: rawFile,
            annotations: storedAnnotations,
            note: ""
        )

        var updated = items
        updated.insert(item, at: 0)
        let cap = max(10, maxItems)
        if updated.count > cap {
            let overflow = updated.suffix(from: cap)
            for old in overflow {
                removeFiles(for: old)
                thumbnailCache.removeObject(forKey: old.id as NSUUID)
            }
            updated = Array(updated.prefix(cap))
        }

        items = updated
        persistIndex()
        recomputeDiskUsage()
        return item
    }

    func loadImage(for item: ScreenshotHistoryItem) -> CGImage? {
        let url = directoryURL.appendingPathComponent(item.imageFileName)
        return loadCGImage(at: url)
    }

    func loadRawOrFinalImage(for item: ScreenshotHistoryItem) -> CGImage? {
        if let rawName = item.rawImageFileName {
            let rawURL = directoryURL.appendingPathComponent(rawName)
            if let cg = loadCGImage(at: rawURL) {
                return cg
            }
        }
        return loadImage(for: item)
    }

    func thumbnail(for item: ScreenshotHistoryItem) -> NSImage? {
        let key = item.id as NSUUID
        if let cached = thumbnailCache.object(forKey: key) {
            return cached
        }
        let url = directoryURL.appendingPathComponent(item.imageFileName)
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 520,
            kCGImageSourceCreateThumbnailWithTransform: true
        ]
        guard let cgThumb = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        let img = NSImage(cgImage: cgThumb, size: NSSize(width: cgThumb.width, height: cgThumb.height))
        thumbnailCache.setObject(img, forKey: key)
        return img
    }

    func updateNote(id: UUID, note: String) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].note = note
        persistIndex()
    }

    func delete(id: UUID) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        let removed = items.remove(at: idx)
        removeFiles(for: removed)
        thumbnailCache.removeObject(forKey: removed.id as NSUUID)
        persistIndex()
        recomputeDiskUsage()
    }

    func clearAll() {
        for item in items {
            removeFiles(for: item)
        }
        items.removeAll()
        thumbnailCache.removeAllObjects()
        persistIndex()
        recomputeDiskUsage()
    }

    var formattedDiskUsage: String {
        ByteCountFormatter.string(fromByteCount: Int64(totalBytes), countStyle: .file)
    }

    // MARK: - Persistence Helpers

    private func loadFromDisk() {
        guard let data = try? Data(contentsOf: indexURL),
              let decoded = try? JSONDecoder().decode([ScreenshotHistoryItem].self, from: data) else {
            items = []
            recomputeDiskUsage()
            return
        }
        let fm = FileManager.default
        var needsPersist = false
        items = decoded
            .filter { item in
                fm.fileExists(atPath: directoryURL.appendingPathComponent(item.imageFileName).path)
            }
            .map { item in
                // Migrate entries recorded by older versions that kept the un-redacted raw image.
                guard Self.containsRedaction(item.annotations) else { return item }
                needsPersist = true
                if let raw = item.rawImageFileName {
                    try? fm.removeItem(at: directoryURL.appendingPathComponent(raw))
                }
                return ScreenshotHistoryItem(
                    id: item.id,
                    createdAt: item.createdAt,
                    width: item.width,
                    height: item.height,
                    scaleFactor: item.scaleFactor,
                    sourceAppName: item.sourceAppName,
                    actionKind: item.actionKind,
                    savedFilePath: item.savedFilePath,
                    imageFileName: item.imageFileName,
                    rawImageFileName: nil,
                    annotations: [],
                    note: item.note
                )
            }
        if needsPersist {
            persistIndex()
        }
        recomputeDiskUsage()
    }

    static func containsRedaction(_ annotations: [AnnotationItem]) -> Bool {
        annotations.contains { item in
            if case .mosaic = item { return true }
            return false
        }
    }

    private func persistIndex() {
        let snapshot = items
        let targetURL = indexURL
        let dirURL = directoryURL
        ioQueue.async {
            try? FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted]
            if let data = try? encoder.encode(snapshot) {
                try? data.write(to: targetURL, options: .atomic)
            }
        }
    }

    private func removeFiles(for item: ScreenshotHistoryItem) {
        let fm = FileManager.default
        try? fm.removeItem(at: directoryURL.appendingPathComponent(item.imageFileName))
        if let raw = item.rawImageFileName {
            try? fm.removeItem(at: directoryURL.appendingPathComponent(raw))
        }
    }

    private func recomputeDiskUsage() {
        let fm = FileManager.default
        var bytes: UInt64 = 0
        for item in items {
            let mainPath = directoryURL.appendingPathComponent(item.imageFileName).path
            if let attrs = try? fm.attributesOfItem(atPath: mainPath),
               let size = attrs[.size] as? UInt64 {
                bytes += size
            }
            if let raw = item.rawImageFileName {
                let rawPath = directoryURL.appendingPathComponent(raw).path
                if let attrs = try? fm.attributesOfItem(atPath: rawPath),
                   let size = attrs[.size] as? UInt64 {
                    bytes += size
                }
            }
        }
        totalBytes = bytes
    }

    private func writePNG(_ cgImage: CGImage, to url: URL) -> Bool {
        try? FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            return false
        }
        CGImageDestinationAddImage(dest, cgImage, nil)
        return CGImageDestinationFinalize(dest)
    }

    private func loadCGImage(at url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }
}
