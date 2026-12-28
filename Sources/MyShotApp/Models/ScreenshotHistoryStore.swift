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
    /// Text was recognized from it; the text is kept as the entry's note, so search finds it.
    case ocr

    func displayName(isEnglish: Bool) -> String {
        switch self {
        case .copy: return L10n.t("已复制", "Copied", isEnglish: isEnglish)
        case .save: return L10n.t("已保存", "Saved", isEnglish: isEnglish)
        case .pin: return L10n.t("贴图", "Pinned", isEnglish: isEnglish)
        case .beautify: return L10n.t("带壳美化", "Beautified", isEnglish: isEnglish)
        case .scroll: return L10n.t("长截图", "Scrolling", isEnglish: isEnglish)
        case .window: return L10n.t("窗口截图", "Window", isEnglish: isEnglish)
        case .ocr: return L10n.t("识别文字", "Text", isEnglish: isEnglish)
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
        case .ocr: return "text.viewfinder"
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

    /// The source shown on the card. Some captures have no app behind them and were stored under
    /// a placeholder ("ScrollCapture", "Pin", "Desktop"); those read as words in the UI language.
    func displaySourceName(isEnglish: Bool) -> String {
        switch sourceAppName {
        case "ScrollCapture": return HistoryActionKind.scroll.displayName(isEnglish: isEnglish)
        case "Pin": return L10n.t("贴图", "Pin", isEnglish: isEnglish)
        case "Desktop": return L10n.t("桌面", "Desktop", isEnglish: isEnglish)
        default: return sourceAppName
        }
    }

    /// Shared: search runs `matches` on every entry for each keystroke, and creating a
    /// DateFormatter per call made typing lag with a long history.
    private static let searchDateFormatter: DateFormatter = {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd HH:mm"
        return fmt
    }()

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

        let dateStr = Self.searchDateFormatter.string(from: createdAt).lowercased()

        let fileName = savedFilePath.map { URL(fileURLWithPath: $0).lastPathComponent.lowercased() } ?? ""
        let haystacks = [
            sourceAppName.lowercased(),
            displaySourceName(isEnglish: false).lowercased(),
            displaySourceName(isEnglish: true).lowercased(),
            note.lowercased(),
            fileName,
            // As the card shows it, and as people type it.
            dimensionText,
            "\(width) x \(height)",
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
    /// Decodes thumbnails off the main thread, a few at a time, so scrolling the history stays smooth.
    private let thumbnailQueue: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "io.myshot.history.thumbnails"
        queue.qualityOfService = .userInitiated
        queue.maxConcurrentOperationCount = max(1, min(3, ProcessInfo.processInfo.activeProcessorCount - 1))
        return queue
    }()
    /// Main queue only: callers waiting for a thumbnail that is being decoded, so each is decoded once.
    private var thumbnailWaiters: [UUID: [(NSImage?) -> Void]] = [:]
    /// IO queue only: whether the last index write failed, so a full disk is reported once, not on every capture.
    private var indexWriteFailing = false
    /// IO queue only: the index on disk lists entries that were not read, and no copy of it could
    /// be kept. Overwriting it would lose them, and their images at the next launch.
    private var hasUnkeptIndex = false
    /// Main queue only: what the last read of the index says about images it does not list.
    private var indexState = IndexState.missing
    /// Brings entries whose files are written back to the main queue, to be listed.
    private let handoff = MainQueueHandoff()
    /// A problem found before `onProblem` was set (for example a damaged index at launch).
    private var unreportedProblem: String?

    /// Called on the main queue when history cannot be read or written, with a message for the user.
    var onProblem: ((String) -> Void)? {
        didSet {
            if let problem = unreportedProblem, let onProblem {
                unreportedProblem = nil
                onProblem(problem)
            }
        }
    }
    /// On-disk bytes per entry (final + raw PNG), kept so `totalBytes` never needs a full rescan.
    private var fileSizes: [UUID: UInt64] = [:]
    /// Entries removed by the last `delete(ids:)`, with their former positions. Their files stay on disk
    /// until the deletion is final, so the delete can be undone.
    private var pendingDeletion: [(index: Int, item: ScreenshotHistoryItem, bytes: UInt64)] = []
    /// Main queue only: how often history was cleared, to tell captures taken before from later ones.
    private var clearCount = 0
    /// How many entries the last delete removed while it can still be undone; 0 when there is nothing to undo.
    @Published private(set) var undoableDeleteCount: Int = 0

    private enum IndexState {
        /// Read in full; it was last written at this date.
        case read(writtenAt: Date)
        /// Could not be read, and was kept under another name.
        case setAside
        /// Not there.
        case missing
        /// Some of it could not be read, or it is still in the way: which images it lists is unknown.
        case incomplete
    }

    /// - Parameter settlesImages: false to leave images the index does not list alone until
    ///   `settleUnlistedImages()`, while another instance may still be writing its own.
    init(directoryURL: URL? = nil, settlesImages: Bool = true) {
        let dir = directoryURL ?? ScreenshotHistoryStore.defaultDirectoryURL()
        self.directoryURL = dir
        self.indexURL = dir.appendingPathComponent("history.json")
        self.thumbnailCache.countLimit = 120
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        loadFromDisk()
        if settlesImages {
            settleUnlistedImages()
        }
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
        note: String = "",
        maxItems: Int = 200,
        completion: ((ScreenshotHistoryItem?) -> Void)? = nil
    ) {
        let dirURL = directoryURL
        let handoff = self.handoff
        let clearCountAtCapture = clearCount
        ioQueue.async { [weak self] in
            let entry = Self.writeEntry(
                in: dirURL,
                image: image,
                rawImage: rawImage,
                annotations: annotations,
                scaleFactor: scaleFactor,
                actionKind: actionKind,
                sourceAppName: sourceAppName,
                savedFilePath: savedFilePath,
                note: note
            )
            handoff.send {
                guard let self else {
                    completion?(nil)
                    return
                }
                guard let entry else {
                    self.reportProblem(L10n.t(
                        "无法把截图写入历史记录，请检查磁盘空间",
                        "Could not add the capture to history — check free disk space"
                    ))
                    completion?(nil)
                    return
                }
                guard self.clearCount == clearCountAtCapture else {
                    // History was cleared while this one was being written: it goes too.
                    self.removeFilesInBackground(for: [entry.item])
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
        savedFilePath: String?,
        note: String
    ) -> (item: ScreenshotHistoryItem, bytes: UInt64)? {
        let id = UUID()
        let imgFile = "\(id.uuidString).png"
        guard writePNG(image, to: dirURL.appendingPathComponent(imgFile), in: dirURL, scaleFactor: scaleFactor) else { return nil }

        // A mosaic (manual or smart redaction) hides content on purpose: keeping the un-redacted raw
        // image would leak it to disk. Store such captures flattened, without raw image or annotations.
        let isRedacted = containsRedaction(annotations)
        let storedAnnotations = isRedacted ? [] : annotations

        var rawFile: String? = nil
        if !isRedacted, let raw = rawImage {
            let candidate = "\(id.uuidString)_raw.png"
            if writePNG(raw, to: dirURL.appendingPathComponent(candidate), in: dirURL, scaleFactor: scaleFactor) {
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
            note: note
        )
        return (item, diskSize(of: item, in: dirURL))
    }

    func loadImage(for item: ScreenshotHistoryItem) -> CGImage? {
        let url = directoryURL.appendingPathComponent(item.imageFileName)
        return loadCGImage(at: url)
    }

    /// The entry to edit again: its original with the annotations as separate items. When the
    /// original is not there (its file is gone, or could not be written), the finished image without
    /// them, since they are part of it already and would be drawn twice.
    func loadEditable(for item: ScreenshotHistoryItem) -> (image: CGImage, annotations: [AnnotationItem])? {
        if let rawName = item.rawImageFileName,
           let raw = loadCGImage(at: directoryURL.appendingPathComponent(rawName)) {
            return (raw, item.annotations)
        }
        return loadImage(for: item).map { ($0, []) }
    }

    /// The thumbnail if it has already been decoded. Never reads the disk, so it is cheap in a view body.
    func cachedThumbnail(for item: ScreenshotHistoryItem) -> NSImage? {
        thumbnailCache.object(forKey: item.id as NSUUID)
    }

    /// Main queue only. Decodes the thumbnail in the background and calls `completion` on the main queue
    /// (at once if it is cached). Requests for an entry that is already being decoded share that work.
    func loadThumbnail(for item: ScreenshotHistoryItem, completion: @escaping (NSImage?) -> Void) {
        if let cached = cachedThumbnail(for: item) {
            completion(cached)
            return
        }
        let id = item.id
        if thumbnailWaiters[id] != nil {
            thumbnailWaiters[id]?.append(completion)
            return
        }
        thumbnailWaiters[id] = [completion]
        let url = imageURL(for: item)
        thumbnailQueue.addOperation {
            let image = Self.makeThumbnail(at: url)
            DispatchQueue.main.async {
                if let image {
                    self.thumbnailCache.setObject(image, forKey: id as NSUUID)
                }
                let waiters = self.thumbnailWaiters.removeValue(forKey: id) ?? []
                for waiter in waiters {
                    waiter(image)
                }
            }
        }
    }

    static func makeThumbnail(at url: URL, maxPixelSize: Int = 520) -> NSImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceCreateThumbnailWithTransform: true
        ]
        guard let cgThumb = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        return NSImage(cgImage: cgThumb, size: NSSize(width: cgThumb.width, height: cgThumb.height))
    }

    func updateNote(id: UUID, note: String) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].note = note
        persistIndex()
    }

    /// Notes where an entry was saved after it was recorded, so its card shows the file in Finder
    /// from then on instead of saving another copy, and the Saved filter lists it.
    func markSaved(id: UUID, path: String) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].savedFilePath = path
        persistIndex()
    }

    func delete(id: UUID) {
        delete(ids: [id])
    }

    /// Removes the entries from history at once; their files go when the deletion is final
    /// (the next delete, `finalizePendingDeletion()`, or quitting), so `undoDelete()` can bring them back.
    func delete(ids: Set<UUID>) {
        finalizePendingDeletion()
        var removed: [(index: Int, item: ScreenshotHistoryItem, bytes: UInt64)] = []
        for (index, item) in items.enumerated() where ids.contains(item.id) {
            removed.append((index, item, fileSizes[item.id] ?? 0))
        }
        guard !removed.isEmpty else { return }
        items.removeAll { ids.contains($0.id) }
        for entry in removed {
            fileSizes.removeValue(forKey: entry.item.id)
        }
        updateTotalBytes()
        pendingDeletion = removed
        undoableDeleteCount = removed.count
        persistIndex()
    }

    /// Puts back what the last delete removed, in date order (newest first, as history lists
    /// them). Captures taken while the undo was offered shifted the old positions, so those are
    /// not used. Returns how many entries came back.
    @discardableResult
    func undoDelete() -> Int {
        guard !pendingDeletion.isEmpty else { return 0 }
        var updated = items
        for entry in pendingDeletion.sorted(by: { $0.index < $1.index }) {
            let position = updated.firstIndex(where: { $0.createdAt <= entry.item.createdAt }) ?? updated.count
            updated.insert(entry.item, at: position)
            fileSizes[entry.item.id] = entry.bytes
        }
        let restored = pendingDeletion.count
        pendingDeletion = []
        undoableDeleteCount = 0
        items = updated
        updateTotalBytes()
        persistIndex()
        return restored
    }

    /// Makes the last delete permanent: its files are removed and it can no longer be undone.
    func finalizePendingDeletion() {
        guard !pendingDeletion.isEmpty else { return }
        let removed = pendingDeletion.map(\.item)
        pendingDeletion = []
        undoableDeleteCount = 0
        for item in removed {
            thumbnailCache.removeObject(forKey: item.id as NSUUID)
        }
        removeFilesInBackground(for: removed)
    }

    /// Where the entry's (annotated) image is stored, for dragging it out or previewing it.
    func imageURL(for item: ScreenshotHistoryItem) -> URL {
        directoryURL.appendingPathComponent(item.imageFileName)
    }

    /// Removes every entry, captures still being written included.
    func clearAll() {
        clearCount += 1
        finalizePendingDeletion()
        let removed = items
        items.removeAll()
        fileSizes.removeAll()
        thumbnailCache.removeAllObjects()
        updateTotalBytes()
        removeFilesInBackground(for: removed)
        // Clearing history covers what a damaged index still lists: without the copies, its images
        // are removed as unlisted at the next launch.
        for backup in DamagedFile.backups(of: indexURL) {
            try? FileManager.default.removeItem(at: backup)
        }
        ioQueue.async { [weak self] in self?.hasUnkeptIndex = false }
        persistIndex()
    }

    /// Re-reads the index from disk (e.g. after another instance that owned it has quit).
    func reloadFromDisk() {
        finalizePendingDeletion()
        thumbnailCache.removeAllObjects()
        loadFromDisk()
        settleUnlistedImages()
    }

    /// Main queue only. Blocks until queued file and index writes are done; call before the process
    /// exits. A capture whose files are written but which is not listed yet is listed first:
    /// without that it would be missing from history. An index that could not be written, on a
    /// full disk say, is tried once more.
    func waitForPendingWrites() {
        finalizePendingDeletion()
        ioQueue.sync {}
        handoff.runWaiting()
        if ioQueue.sync(execute: { indexWriteFailing }) {
            persistIndex()
            ioQueue.sync {}
        }
    }

    var formattedDiskUsage: String {
        ByteCountFormatter.string(fromByteCount: Int64(totalBytes), countStyle: .file)
    }

    // MARK: - Persistence Helpers

    private func loadFromDisk() {
        // No index yet (first launch, or history was never used) is not a problem by itself:
        // `settleUnlistedImages` tells whether there was one.
        guard FileManager.default.fileExists(atPath: indexURL.path) else {
            indexState = .missing
            items = []
            fileSizes = [:]
            updateTotalBytes()
            return
        }
        let decoded: [ScreenshotHistoryItem]
        let unreadableCount: Int
        // Taken before anything below writes the index again.
        let writtenAt = Self.modificationDate(of: indexURL)
        do {
            let data = try Data(contentsOf: indexURL)
            let entries = try JSONDecoder().decode([LossyElement<ScreenshotHistoryItem>].self, from: data)
            decoded = entries.compactMap(\.value)
            unreadableCount = entries.count - decoded.count
        } catch {
            // Keep the damaged index instead of overwriting it with the next capture, so the
            // entries (whose images are still in the folder) can be recovered.
            NSLog("[myShot] History index could not be read: \(error)")
            let backupURL = DamagedFile.moveAside(indexURL)
            items = []
            fileSizes = [:]
            updateTotalBytes()
            if let backupURL {
                indexState = .setAside
                reportProblem(L10n.t(
                    "历史记录索引无法读取，已备份为 \(backupURL.lastPathComponent)，历史按图片重新列出",
                    "The history index could not be read. It was kept as \(backupURL.lastPathComponent), and history is listed again from its images"
                ))
            } else {
                indexState = .incomplete
                ioQueue.async { [weak self] in self?.hasUnkeptIndex = true }
                reportProblem(L10n.t("历史记录索引已损坏，无法读取", "The history index is damaged and could not be read"))
            }
            return
        }
        if unreadableCount == 0, let writtenAt {
            indexState = .read(writtenAt: writtenAt)
        } else {
            indexState = .incomplete
        }
        let fm = FileManager.default
        var needsPersist = false
        if unreadableCount > 0 {
            // The next write leaves these entries out, so the index is kept as it was first.
            NSLog("[myShot] \(unreadableCount) history entries could not be read")
            if let backupURL = DamagedFile.copyAside(indexURL) {
                needsPersist = true
                reportProblem(L10n.t(
                    "历史记录里有 \(unreadableCount) 条无法读取，原索引已备份为 \(backupURL.lastPathComponent)",
                    "\(unreadableCount) history entries could not be read. The index was kept as \(backupURL.lastPathComponent)"
                ))
            } else {
                ioQueue.async { [weak self] in self?.hasUnkeptIndex = true }
                reportProblem(L10n.t(
                    "历史记录里有 \(unreadableCount) 条无法读取",
                    "\(unreadableCount) history entries could not be read"
                ))
            }
        }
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

    /// Main queue only.
    private func reportProblem(_ message: String) {
        if let onProblem {
            onProblem(message)
        } else if unreportedProblem == nil {
            // The first one is the cause; later ones follow from it.
            unreportedProblem = message
        }
    }

    private func persistIndex() {
        let snapshot = items
        let targetURL = indexURL
        let dirURL = directoryURL
        ioQueue.async { [weak self] in
            do {
                try FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted]
                if let self, self.hasUnkeptIndex {
                    try DamagedFile.keepBeforeSaving(targetURL)
                    self.hasUnkeptIndex = false
                }
                try encoder.encode(snapshot).write(to: targetURL, options: .atomic)
                self?.indexWriteFailing = false
            } catch {
                NSLog("[myShot] Failed to save the history index: \(error)")
                guard let self, !self.indexWriteFailing else { return }
                self.indexWriteFailing = true
                DispatchQueue.main.async {
                    self.reportProblem(L10n.t(
                        "无法保存历史记录索引，请检查磁盘空间和文件夹权限",
                        "Could not save the history index — check free disk space and folder permissions"
                    ))
                }
            }
        }
    }

    /// Main queue only. Deals with images in the history folder that no entry lists.
    ///
    /// Those newer than the index were never in it: it could not be written after they were taken,
    /// or myShot stopped before it was. They are listed again, as all images are when the index is
    /// gone. Older ones were taken out of it: a delete that was still undoable when myShot was
    /// force-quit, or an entry dropped because its image was gone. They would stay on disk for
    /// good, un-redacted originals included, so they are removed.
    ///
    /// Only names myShot gives history images (`<UUID>.png`, `<UUID>_raw.png`) are touched.
    func settleUnlistedImages() {
        let indexDate: Date?
        switch indexState {
        case .read(let writtenAt): indexDate = writtenAt
        case .setAside, .missing: indexDate = nil
        case .incomplete: return
        }
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directoryURL.path)) ?? []
        let listed = Set(items.flatMap { [$0.imageFileName, $0.rawImageFileName].compactMap { $0 } })
        let recovered = names
            .filter { !listed.contains($0) && Self.isHistoryImageFileName($0) }
            .compactMap { Self.recoveredEntry(fileName: $0, in: directoryURL, newerThan: indexDate) }
        if !recovered.isEmpty {
            for item in recovered {
                fileSizes[item.id] = Self.diskSize(of: item, in: directoryURL)
            }
            items = (items + recovered).sorted { $0.createdAt > $1.createdAt }
            updateTotalBytes()
            persistIndex()
            if case .missing = indexState {
                reportProblem(L10n.t(
                    "历史记录索引不见了，已按图片重新列出 \(recovered.count) 张截图",
                    "The history index was missing. Captures listed again from their images: \(recovered.count)"
                ))
            }
        }
        // The images of a damaged index are listed nowhere else: while its copy is kept, they are too.
        if DamagedFile.backups(of: indexURL).isEmpty {
            removeUnlistedImageFiles(keeping: items)
        }
    }

    /// An entry for an image the index does not list, from what the file itself says. The original
    /// under its annotations is left out: the annotations were only in the index, so editing it
    /// again would open without them.
    private static func recoveredEntry(fileName: String, in dirURL: URL, newerThan indexDate: Date?) -> ScreenshotHistoryItem? {
        let url = dirURL.appendingPathComponent(fileName)
        guard let id = UUID(uuidString: url.deletingPathExtension().lastPathComponent),
              let date = modificationDate(of: url),
              indexDate.map({ date > $0 }) ?? true,
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              // Not one that was cut off while it was being written.
              CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int else {
            return nil
        }
        // Written as the resolution; PNG keeps it per metre, so it reads back slightly off.
        let dpi = properties[kCGImagePropertyDPIWidth] as? Double ?? 72
        return ScreenshotHistoryItem(
            id: id,
            createdAt: date,
            width: width,
            height: height,
            scaleFactor: max(1, (dpi / 72 * 100).rounded() / 100),
            sourceAppName: "Desktop",
            actionKind: .copy,
            savedFilePath: nil,
            imageFileName: fileName,
            rawImageFileName: nil,
            annotations: [],
            note: ""
        )
    }

    private static func modificationDate(of url: URL) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
    }

    private func removeUnlistedImageFiles(keeping listed: [ScreenshotHistoryItem]) {
        let referenced = Set(listed.flatMap { [$0.imageFileName, $0.rawImageFileName].compactMap { $0 } })
        let dirURL = directoryURL
        ioQueue.async {
            let fm = FileManager.default
            guard let names = try? fm.contentsOfDirectory(atPath: dirURL.path) else { return }
            for name in names where !referenced.contains(name) && Self.isHistoryImageFileName(name) {
                try? fm.removeItem(at: dirURL.appendingPathComponent(name))
            }
        }
    }

    static func isHistoryImageFileName(_ name: String) -> Bool {
        guard name.hasSuffix(".png") else { return false }
        var stem = String(name.dropLast(4))
        if stem.hasSuffix("_raw") { stem = String(stem.dropLast(4)) }
        return UUID(uuidString: stem) != nil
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

    /// The file is what dragging and exporting from history hand out, so it carries its resolution.
    private static func writePNG(_ cgImage: CGImage, to url: URL, in dirURL: URL, scaleFactor: CGFloat) -> Bool {
        try? FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)
        return ClipboardService.writeImage(cgImage, to: url, format: .Png, lossyQuality: 1, scaleFactor: scaleFactor)
    }

    private func loadCGImage(at url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }
}

/// Connects a capture just added to history with what is learned about it afterwards: the file it
/// is saved to from its thumbnail, or the text read from it. The entry is written in the
/// background, so either can come first. Main queue only.
final class HistoryEntryLink {
    private let store: ScreenshotHistoryStore
    private var entryID: UUID?
    private var savedPath: String?
    private var note: String?

    init(store: ScreenshotHistoryStore) {
        self.store = store
    }

    /// The entry is in history; nil when it could not be written.
    func recorded(_ item: ScreenshotHistoryItem?) {
        entryID = item?.id
        markSavedWhenBothKnown()
        addNoteWhenBothKnown()
    }

    /// Text read from the capture, kept as the entry's note so a search finds it.
    func recognized(_ text: String) {
        note = text
        addNoteWhenBothKnown()
    }

    func saved(to path: String) {
        savedPath = path
        markSavedWhenBothKnown()
    }

    private func markSavedWhenBothKnown() {
        guard let entryID, let savedPath else { return }
        store.markSaved(id: entryID, path: savedPath)
    }

    private func addNoteWhenBothKnown() {
        guard let entryID, let note else { return }
        store.updateNote(id: entryID, note: note)
        self.note = nil
    }
}
