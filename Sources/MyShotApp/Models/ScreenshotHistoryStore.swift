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
    /// On-disk bytes per entry (final + raw PNG), kept so `totalBytes` never needs a full rescan.
    private var fileSizes: [UUID: UInt64] = [:]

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

    /// Records a capture without blocking the main thread: PNG encoding and file writes run on the
    /// serial IO queue, then the index is updated on the main queue and `completion` is called there.
    func record(
        image: CGImage,
        rawImage: CGImage? = nil,
        annotations: [AnnotationItem] = [],
        scaleFactor: CGFloat = 2.0,
        actionKind: HistoryActionKind,
        sourceAppName: String? = nil,
        savedFilePath: String? = nil,
        maxItems: Int = 200,
        completion: ((ScreenshotHistoryItem?) -> Void)? = nil
    ) {
        let dirURL = directoryURL
        ioQueue.async { [weak self] in
            let entry = Self.writeEntry(
                in: dirURL,
                image: image,
                rawImage: rawImage,
                annotations: annotations,
                scaleFactor: scaleFactor,
                actionKind: actionKind,
                sourceAppName: sourceAppName,
                savedFilePath: savedFilePath
            )
            DispatchQueue.main.async {
                guard let self, let entry else {
                    completion?(nil)
                    return
                }
                self.insert(entry.item, bytes: entry.bytes, maxItems: maxItems)
                completion?(entry.item)
            }
        }
    }

    /// Main queue only: add a freshly written entry, trim to `maxItems`, and persist the index.
    private func insert(_ item: ScreenshotHistoryItem, bytes: UInt64, maxItems: Int) {
        var updated = items
        updated.insert(item, at: 0)
        fileSizes[item.id] = bytes
        let cap = max(10, maxItems)
        var overflow: [ScreenshotHistoryItem] = []
        if updated.count > cap {
            overflow = Array(updated.suffix(from: cap))
            for old in overflow {
                fileSizes.removeValue(forKey: old.id)
                thumbnailCache.removeObject(forKey: old.id as NSUUID)
            }
            updated = Array(updated.prefix(cap))
        }

        items = updated
        updateTotalBytes()
        removeFilesInBackground(for: overflow)
        persistIndex()
    }

    /// IO queue only: encode and write the PNG files of one entry. Touches no instance state.
    private static func writeEntry(
        in dirURL: URL,
        image: CGImage,
        rawImage: CGImage?,
        annotations: [AnnotationItem],
        scaleFactor: CGFloat,
        actionKind: HistoryActionKind,
        sourceAppName: String?,
        savedFilePath: String?
    ) -> (item: ScreenshotHistoryItem, bytes: UInt64)? {
        let id = UUID()
        let imgFile = "\(id.uuidString).png"
        guard writePNG(image, to: dirURL.appendingPathComponent(imgFile), in: dirURL) else { return nil }

        // A mosaic (manual or smart redaction) hides content on purpose: keeping the un-redacted raw
        // image would leak it to disk. Store such captures flattened, without raw image or annotations.
        let isRedacted = containsRedaction(annotations)
        let storedAnnotations = isRedacted ? [] : annotations

        var rawFile: String? = nil
        if !isRedacted, let raw = rawImage {
            let candidate = "\(id.uuidString)_raw.png"
            if writePNG(raw, to: dirURL.appendingPathComponent(candidate), in: dirURL) {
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
        return (item, diskSize(of: item, in: dirURL))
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
        fileSizes.removeValue(forKey: removed.id)
        thumbnailCache.removeObject(forKey: removed.id as NSUUID)
        updateTotalBytes()
        removeFilesInBackground(for: [removed])
        persistIndex()
    }

    func clearAll() {
        let removed = items
        items.removeAll()
        fileSizes.removeAll()
        thumbnailCache.removeAllObjects()
        updateTotalBytes()
        removeFilesInBackground(for: removed)
        persistIndex()
    }

    /// Re-reads the index from disk (e.g. after another instance that owned it has quit).
    func reloadFromDisk() {
        thumbnailCache.removeAllObjects()
        loadFromDisk()
    }

    /// Blocks until queued file and index writes are done; call before the process exits.
    func waitForPendingWrites() {
        ioQueue.sync {}
    }

    var formattedDiskUsage: String {
        ByteCountFormatter.string(fromByteCount: Int64(totalBytes), countStyle: .file)
    }

    // MARK: - Persistence Helpers

    private func loadFromDisk() {
        guard let data = try? Data(contentsOf: indexURL),
              let decoded = try? JSONDecoder().decode([ScreenshotHistoryItem].self, from: data) else {
            items = []
            fileSizes = [:]
            updateTotalBytes()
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
        // One-time scan at launch; afterwards sizes are tracked per entry as they are added or removed.
        var sizes: [UUID: UInt64] = [:]
        for item in items {
            sizes[item.id] = Self.diskSize(of: item, in: directoryURL)
        }
        fileSizes = sizes
        updateTotalBytes()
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

    private func removeFilesInBackground(for removed: [ScreenshotHistoryItem]) {
        guard !removed.isEmpty else { return }
        let dirURL = directoryURL
        ioQueue.async {
            let fm = FileManager.default
            for item in removed {
                try? fm.removeItem(at: dirURL.appendingPathComponent(item.imageFileName))
                if let raw = item.rawImageFileName {
                    try? fm.removeItem(at: dirURL.appendingPathComponent(raw))
                }
            }
        }
    }

    private func updateTotalBytes() {
        totalBytes = fileSizes.values.reduce(0, +)
    }

    private static func diskSize(of item: ScreenshotHistoryItem, in dirURL: URL) -> UInt64 {
        let fm = FileManager.default
        var bytes: UInt64 = 0
        for name in [item.imageFileName, item.rawImageFileName].compactMap({ $0 }) {
            if let attrs = try? fm.attributesOfItem(atPath: dirURL.appendingPathComponent(name).path),
               let size = attrs[.size] as? UInt64 {
                bytes += size
            }
        }
        return bytes
    }

    private static func writePNG(_ cgImage: CGImage, to url: URL, in dirURL: URL) -> Bool {
        try? FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)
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
