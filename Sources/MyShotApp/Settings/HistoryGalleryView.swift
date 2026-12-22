import AppKit
import SwiftUI

struct HistoryGalleryView: View {
    @ObservedObject var historyStore: ScreenshotHistoryStore
    @ObservedObject var configStore: AppConfigStore
    let onCopy: (ScreenshotHistoryItem) -> Void
    let onReEdit: (ScreenshotHistoryItem) -> Void
    let onRePin: (ScreenshotHistoryItem) -> Void
    let onSaveOrReveal: (ScreenshotHistoryItem) -> Void

    @State private var searchText: String = ""
    @FocusState private var searchFocused: Bool
    @State private var selectedFilter: HistoryFilter = .all
    @State private var showClearConfirm: Bool = false
    /// Selected entries; click selects one, ⌘-click toggles, ⇧-click selects a range.
    @State private var selection: Set<UUID> = []
    /// The entry a ⇧ range starts from; it stays put while ⇧-click or ⇧-arrows move the other end.
    @State private var anchorID: UUID?
    /// The entry arrow keys move from: the last one clicked or moved to.
    @State private var leadID: UUID?
    @State private var gridWidth: CGFloat = 0
    @State private var scrollTarget: UUID?
    /// Changes with every delete, restarting the countdown after which it can no longer be undone.
    @State private var deleteToken = UUID()
    /// The entry whose note is being edited, and the text typed so far.
    @State private var noteEditingID: UUID?
    /// The entry the note is for. Kept apart from `noteEditingID`, which the alert clears when it
    /// closes, possibly before its Save action runs.
    @State private var noteTargetID: UUID?
    @State private var noteDraft = ""

    /// Card width the grid aims for, set with the size slider in the footer (like Finder's icon size).
    @AppStorage("historyCardWidth") private var cardWidth: Double = 220
    private static let cardWidthRange: ClosedRange<Double> = 170...360
    private static let gridSpacing: CGFloat = 14
    private static let gridPadding: CGFloat = 18
    private static let undoWindowNanoseconds: UInt64 = 8_000_000_000

    private var isEnglish: Bool { configStore.isEnglish }
    private var isHistoryEnabled: Bool { configStore.config.history_enabled }

    private var filtered: [ScreenshotHistoryItem] {
        historyStore.filteredItems(query: searchText, filter: selectedFilter)
    }

    /// Selected entries that are visible under the current search and filter, in display order.
    private var selectedVisible: [ScreenshotHistoryItem] {
        filtered.filter { selection.contains($0.id) }
    }

    /// The visible entries under date headings (Today, Yesterday, This Week, …), newest first.
    private var sections: [HistoryDateSection<ScreenshotHistoryItem>] {
        HistoryDateSection.group(filtered, date: \.createdAt, isEnglish: isEnglish)
    }

    /// Columns the adaptive grid lays out at the current width, for ↑ / ↓.
    private var columnCount: Int {
        let available = gridWidth - Self.gridPadding * 2
        return max(1, Int((available + Self.gridSpacing) / (CGFloat(cardWidth) + Self.gridSpacing)))
    }

    var body: some View {
        VStack(spacing: 0) {
            // Search, Filter & Enable/Disable Bar
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    TextField(
                        L10n.t("搜索应用、尺寸、日期或备注", "Search app, size, date, or note", isEnglish: isEnglish),
                        text: $searchText
                    )
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5))
                    .focused($searchFocused)
                    .onSubmit { moveFromSearchToResults() }
                    .help(L10n.t("搜索 (⌘F)，按回车选中第一个结果", "Search (⌘F); Return selects the first result", isEnglish: isEnglish))
                    if !searchText.isEmpty {
                        Button {
                            searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .iconHelp(L10n.t("清除搜索", "Clear Search", isEnglish: isEnglish))
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(Color.primary.opacity(0.10), lineWidth: 1)
                )

                Picker(L10n.t("筛选", "Filter", isEnglish: isEnglish), selection: $selectedFilter) {
                    ForEach(HistoryFilter.allCases) { filter in
                        Text(filter.displayName(isEnglish: isEnglish)).tag(filter)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 224)

                Divider()
                    .frame(height: 18)

                Toggle(isOn: $configStore.config.history_enabled) {
                    Text(isHistoryEnabled
                         ? L10n.t("已开启", "On", isEnglish: isEnglish)
                         : L10n.t("已关闭", "Off", isEnglish: isEnglish))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(isHistoryEnabled ? .primary : .secondary)
                }
                .toggleStyle(.switch)
                .controlSize(.small)
                .help(L10n.t("开启或关闭截图历史", "Turn history on or off", isEnglish: isEnglish))
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(.bar)

            if !isHistoryEnabled {
                HStack(spacing: 10) {
                    Image(systemName: "pause.circle.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(.orange)
                    Text(L10n.t(
                        "截图历史已关闭，新截图不会再保存到这里。",
                        "History is off. New captures won’t be saved here.",
                        isEnglish: isEnglish
                    ))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    Spacer()
                    Button(L10n.t("开启", "Turn On", isEnglish: isEnglish)) {
                        configStore.config.history_enabled = true
                    }
                    .controlSize(.small)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
                .background(Color.orange.opacity(0.10))
            }

            Divider()

            // Main Grid or Empty State
            if filtered.isEmpty {
                emptyState
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: CGFloat(cardWidth), maximum: CGFloat(cardWidth) * 1.27), spacing: Self.gridSpacing)],
                            alignment: .leading,
                            spacing: Self.gridSpacing,
                            pinnedViews: [.sectionHeaders]
                        ) {
                            ForEach(sections) { section in
                                Section {
                                    ForEach(section.items) { item in
                                        HistoryItemCard(
                                            item: item,
                                            cachedThumbnail: historyStore.cachedThumbnail(for: item),
                                            loadThumbnail: { done in
                                                historyStore.loadThumbnail(for: item, completion: done)
                                            },
                                            imageURL: historyStore.imageURL(for: item),
                                            thumbnailHeight: (CGFloat(cardWidth) * 0.6).rounded(),
                                            isSelected: selection.contains(item.id),
                                            isEnglish: isEnglish,
                                            onSelect: { select(item) },
                                            onOpen: {
                                                selection = [item.id]
                                                anchorID = item.id
                                                leadID = item.id
                                                onReEdit(item)
                                            },
                                            onCopy: { onCopy(item) },
                                            onReEdit: { onReEdit(item) },
                                            onRePin: { onRePin(item) },
                                            onSaveOrReveal: { onSaveOrReveal(item) },
                                            onEditNote: {
                                                noteDraft = item.note
                                                noteTargetID = item.id
                                                noteEditingID = item.id
                                            },
                                            onDelete: { deleteItems([item.id]) }
                                        )
                                        .id(item.id)
                                    }
                                } header: {
                                    sectionHeader(section)
                                }
                            }
                        }
                        .padding(Self.gridPadding)
                    }
                    .background(Color(nsColor: .windowBackgroundColor))
                    .background(
                        GeometryReader { geo in
                            Color.clear
                                .onAppear { gridWidth = geo.size.width }
                                .onChange(of: geo.size.width) { gridWidth = $0 }
                        }
                    )
                    .onChange(of: scrollTarget) { target in
                        guard let target else { return }
                        withAnimation(.easeOut(duration: 0.15)) {
                            proxy.scrollTo(target)
                        }
                    }
                }
                // Here rather than next to the Clear All alert: one view keeps only one `.alert`.
                .alert(
                    L10n.t("备注", "Note", isEnglish: isEnglish),
                    isPresented: Binding(
                        get: { noteEditingID != nil },
                        set: { if !$0 { noteEditingID = nil } }
                    )
                ) {
                    TextField(
                        L10n.t("例如：报销单、设计稿 v2", "For example: receipt, design v2", isEnglish: isEnglish),
                        text: $noteDraft
                    )
                    Button(L10n.t("取消", "Cancel", isEnglish: isEnglish), role: .cancel) {}
                    Button(L10n.t("保存", "Save", isEnglish: isEnglish)) {
                        if let id = noteTargetID {
                            historyStore.updateNote(id: id, note: noteDraft.trimmingCharacters(in: .whitespacesAndNewlines))
                        }
                    }
                } message: {
                    Text(L10n.t("搜索时也会查找备注。", "Notes are included when you search.", isEnglish: isEnglish))
                }
            }

            if historyStore.undoableDeleteCount > 0 {
                undoBanner
            }

            Divider()

            // Bottom Footer: Stats & One-Click Clear
            HStack(spacing: 12) {
                HStack(spacing: 6) {
                    Image(systemName: "internaldrive")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                    Text(L10n.t(
                        "共 \(historyStore.items.count) 条记录 • 占用 \(historyStore.formattedDiskUsage)",
                        "\(historyStore.items.count) \(historyStore.items.count == 1 ? "item" : "items") • \(historyStore.formattedDiskUsage) on disk",
                        isEnglish: isEnglish
                    ))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                }

                Label(
                    L10n.t("只保存在本机，打过码的截图不保留原图", "Stored only on this Mac. Redacted captures keep no original.", isEnglish: isEnglish),
                    systemImage: "lock.fill"
                )
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .lineLimit(1)

                Spacer()

                HStack(spacing: 6) {
                    Image(systemName: "photo")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                    Slider(value: $cardWidth, in: Self.cardWidthRange)
                        .controlSize(.mini)
                        .frame(width: 90)
                        .accessibilityLabel(L10n.t("缩略图大小", "Thumbnail size", isEnglish: isEnglish))
                    Image(systemName: "photo")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                .help(L10n.t("缩略图大小", "Thumbnail size", isEnglish: isEnglish))

                Button {
                    exportItems(selectedVisible)
                } label: {
                    Label(
                        selectedVisible.count > 1
                            ? L10n.t("导出 \(selectedVisible.count) 张…", "Export \(selectedVisible.count)…", isEnglish: isEnglish)
                            : L10n.t("导出…", "Export…", isEnglish: isEnglish),
                        systemImage: "square.and.arrow.up"
                    )
                }
                .controlSize(.small)
                .disabled(selectedVisible.isEmpty)
                .help(L10n.t("把选中的截图复制到一个文件夹 (⌘E)", "Copy the selected screenshots to a folder (⌘E)", isEnglish: isEnglish))

                Button(role: .destructive) {
                    showClearConfirm = true
                } label: {
                    Label(
                        L10n.t("清空", "Clear All", isEnglish: isEnglish),
                        systemImage: "trash"
                    )
                }
                .controlSize(.small)
                .disabled(historyStore.items.isEmpty)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 9)
            .background(.bar)
        }
        .background(WindowKeyMonitor { handleKey($0) })
        .task(id: deleteToken) {
            // A delete can be undone for a few seconds; after that its files are removed.
            try? await Task.sleep(nanoseconds: Self.undoWindowNanoseconds)
            guard !Task.isCancelled else { return }
            historyStore.finalizePendingDeletion()
        }
        .onDisappear {
            historyStore.finalizePendingDeletion()
        }
        .alert(
            L10n.t("清空所有截图历史？", "Clear All Screenshot History?", isEnglish: isEnglish),
            isPresented: $showClearConfirm
        ) {
            Button(L10n.t("取消", "Cancel", isEnglish: isEnglish), role: .cancel) {}
            Button(L10n.t("清空", "Clear All", isEnglish: isEnglish), role: .destructive) {
                historyStore.clearAll()
            }
        } message: {
            Text(L10n.t(
                "截图历史里的图片都会被删除，已保存到文件夹的文件不受影响。",
                "Deletes everything in history. Files you already saved to a folder are kept.",
                isEnglish: isEnglish
            ))
        }
    }

    private var undoBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "trash")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Text(L10n.t(
                "已删除 \(historyStore.undoableDeleteCount) 张截图",
                historyStore.undoableDeleteCount == 1 ? "Deleted 1 screenshot" : "Deleted \(historyStore.undoableDeleteCount) screenshots",
                isEnglish: isEnglish
            ))
            .font(.system(size: 11.5))
            Spacer()
            Button(L10n.t("撤销", "Undo", isEnglish: isEnglish)) {
                undoDelete()
            }
            .controlSize(.small)
            .help("⌘Z")
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 7)
        .background(Color.accentColor.opacity(0.10))
    }

    // MARK: - Selection & keyboard

    private func select(_ item: ScreenshotHistoryItem) {
        let flags = NSEvent.modifierFlags
        if flags.contains(.command) {
            if selection.contains(item.id) {
                selection.remove(item.id)
            } else {
                selection.insert(item.id)
            }
            anchorID = item.id
        } else if flags.contains(.shift),
                  let anchorID,
                  let range = HistoryGridNavigation.range(in: filtered.map(\.id), from: anchorID, to: item.id) {
            selection = range
        } else {
            selection = [item.id]
            anchorID = item.id
        }
        leadID = item.id
        HistoryQuickLook.shared.updateIfVisible(urls: [historyStore.imageURL(for: item)])
    }

    private func deleteItems(_ ids: Set<UUID>) {
        guard !ids.isEmpty else { return }
        // Keep the keyboard position: move to the entry after the deleted ones.
        let order = filtered
        let lastIndex = order.lastIndex(where: { ids.contains($0.id) })
        historyStore.delete(ids: ids)
        selection.subtract(ids)
        if let lastIndex {
            let remaining = order.suffix(from: lastIndex + 1).first { !ids.contains($0.id) }
                ?? order.prefix(upTo: lastIndex).last { !ids.contains($0.id) }
            if selection.isEmpty, let next = remaining {
                selection = [next.id]
                anchorID = next.id
                leadID = next.id
            }
        }
        deleteToken = UUID()
    }

    private func undoDelete() {
        let restored = historyStore.undoDelete()
        guard restored > 0 else {
            NSSound.beep()
            return
        }
        deleteToken = UUID()
    }

    /// Finder-style keys: Space previews, Return edits, ⌫ deletes (⌘Z undoes), arrows move, ⌘A / ⌘C / ⌘F.
    private func handleKey(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let command = flags.contains(.command)
        let key = event.charactersIgnoringModifiers?.lowercased() ?? ""

        if command {
            switch key {
            case "z" where !flags.contains(.shift):
                guard historyStore.undoableDeleteCount > 0 else { return false }
                undoDelete()
                return true
            case "a":
                selection = Set(filtered.map(\.id))
                return true
            case "f":
                searchFocused = true
                return true
            case "c":
                guard selectedVisible.count == 1, let item = selectedVisible.first else { return false }
                onCopy(item)
                return true
            case "e":
                guard !selectedVisible.isEmpty else { return false }
                exportItems(selectedVisible)
                return true
            default:
                break
            }
            // ⌘⌫ deletes, as in Finder.
            if event.keyCode == 51 {
                deleteItems(Set(selectedVisible.map(\.id)))
                return true
            }
            return false
        }

        switch event.keyCode {
        case 49: // Space
            let items = selectedVisible.isEmpty ? Array(filtered.prefix(1)) : selectedVisible
            let start = items.firstIndex { $0.id == leadID } ?? 0
            HistoryQuickLook.shared.toggle(
                urls: items.map { historyStore.imageURL(for: $0) },
                startingAt: start,
                onArrowKey: { moveSelection(keyCode: $0, extend: false) }
            )
            return true
        case 36, 76: // Return, Enter
            guard selectedVisible.count == 1, let item = selectedVisible.first else { return false }
            onReEdit(item)
            return true
        case 51, 117: // Delete, Forward Delete
            let ids = Set(selectedVisible.map(\.id))
            guard !ids.isEmpty else { return false }
            deleteItems(ids)
            return true
        case 53: // Esc
            guard !selection.isEmpty else { return false }
            selection = []
            return true
        case 123, 124, 125, 126: // ← → ↓ ↑
            moveSelection(keyCode: event.keyCode, extend: flags.contains(.shift))
            return true
        default:
            return false
        }
    }

    /// Return in the search box hands the keyboard to the results: arrows, Space, and Return work on
    /// them without a click. With no results the box stays active, to change what was typed.
    private func moveFromSearchToResults() {
        guard let first = filtered.first else { return }
        searchFocused = false
        if selectedVisible.isEmpty {
            selection = [first.id]
            anchorID = first.id
            leadID = first.id
            scrollTarget = first.id
        }
    }

    private func moveSelection(keyCode: UInt16, extend: Bool) {
        let groups = sections
        let items = groups.flatMap(\.items)
        guard !items.isEmpty else { return }
        let current = leadID.flatMap { id in items.firstIndex { $0.id == id } }
        let next: Int
        if let current {
            switch keyCode {
            case 123: next = current - 1
            case 124: next = current + 1
            default:
                // ↑ / ↓ move by a row; each date heading starts a new row.
                next = HistoryGridNavigation.verticalTarget(
                    from: current,
                    down: keyCode == 125,
                    sectionSizes: groups.map(\.items.count),
                    columns: columnCount
                )
            }
        } else {
            next = 0
        }
        let clamped = max(0, min(items.count - 1, next))
        let item = items[clamped]
        let start = anchorID ?? item.id
        if extend, let range = HistoryGridNavigation.range(in: items.map(\.id), from: start, to: item.id) {
            // From the anchor to here, so moving back toward the anchor takes entries out again.
            selection = range
            anchorID = start
        } else {
            selection = [item.id]
            anchorID = item.id
        }
        leadID = item.id
        scrollTarget = item.id
        HistoryQuickLook.shared.updateIfVisible(urls: [historyStore.imageURL(for: item)])
    }

    private func sectionHeader(_ section: HistoryDateSection<ScreenshotHistoryItem>) -> some View {
        HStack(spacing: 6) {
            Text(section.title)
                .font(.system(size: 12, weight: .semibold))
            Text("\(section.items.count)")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .windowBackgroundColor).opacity(0.96))
    }

    /// Copies the chosen screenshots into a folder the user picks, named by when they were taken,
    /// then shows them in Finder.
    private func exportItems(_ items: [ScreenshotHistoryItem]) {
        guard !items.isEmpty else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.prompt = L10n.t("导出到这里", "Export Here", isEnglish: isEnglish)
        panel.message = L10n.t("选择导出 \(items.count) 张截图的文件夹", items.count == 1 ? "Choose a folder for the screenshot" : "Choose a folder for \(items.count) screenshots", isEnglish: isEnglish)
        guard panel.runModal() == .OK, let folder = panel.url else { return }

        let fm = FileManager.default
        var exported: [URL] = []
        for item in items {
            let source = historyStore.imageURL(for: item)
            let ext = source.pathExtension.isEmpty ? "png" : source.pathExtension
            let base = "myShot " + HistoryExportName.timestamp(for: item.createdAt)
            var target = folder.appendingPathComponent(base).appendingPathExtension(ext)
            var counter = 2
            while fm.fileExists(atPath: target.path) {
                target = folder.appendingPathComponent("\(base) \(counter)").appendingPathExtension(ext)
                counter += 1
            }
            do {
                try fm.copyItem(at: source, to: target)
                exported.append(target)
            } catch {
                NSLog("[myShot] History export failed for \(source.lastPathComponent): \(error)")
            }
        }
        if !exported.isEmpty {
            NSWorkspace.shared.activateFileViewerSelecting(exported)
        }
        let failed = items.count - exported.count
        if failed > 0 {
            reportExportFailure(failed: failed, total: items.count, folder: folder)
        }
    }

    /// Says how many screenshots were not exported, which a Finder window with fewer files does not.
    private func reportExportFailure(failed: Int, total: Int, folder: URL) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L10n.t(
            "\(total) 张截图中有 \(failed) 张没有导出",
            "\(failed) of \(total) \(total == 1 ? "screenshot" : "screenshots") could not be exported",
            isEnglish: isEnglish
        )
        alert.informativeText = L10n.t(
            "请检查能否写入「\(folder.lastPathComponent)」、磁盘空间是否足够；图片文件也可能已被删除。",
            "Check that “\(folder.lastPathComponent)” can be written to and has free space. The image files may also have been deleted.",
            isEnglish: isEnglish
        )
        alert.runModal()
    }

    private var emptyState: some View {
        let reason = HistoryEmptyReason(itemCount: historyStore.items.count, isHistoryEnabled: isHistoryEnabled)
        return VStack(spacing: 10) {
            Image(systemName: reason == .noMatch ? "magnifyingglass" : "photo.on.rectangle.angled")
                .font(.system(size: 36))
                .foregroundStyle(.secondary.opacity(0.65))
            Text(emptyTitle(reason))
                .font(.system(size: 14, weight: .semibold))
            Text(emptyMessage(reason))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
            if reason == .noMatch {
                Button(L10n.t("显示全部", "Show All", isEnglish: isEnglish)) {
                    searchText = ""
                    selectedFilter = .all
                }
                .controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func emptyTitle(_ reason: HistoryEmptyReason) -> String {
        switch reason {
        case .noMatch: return L10n.t("未找到匹配的截图", "No Matching Screenshots", isEnglish: isEnglish)
        case .noneYet, .turnedOff: return L10n.t("还没有截图历史", "No History Yet", isEnglish: isEnglish)
        }
    }

    private func emptyMessage(_ reason: HistoryEmptyReason) -> String {
        switch reason {
        case .noMatch:
            return L10n.t("换个关键词或筛选条件试试。", "Try another keyword or filter.", isEnglish: isEnglish)
        case .noneYet:
            let hotkey = HotkeyDisplay.symbols(configStore.config.hotkeys.capture_area)
            return L10n.t("按 \(hotkey) 截图后，复制、保存或贴图的截图会出现在这里。", "Captures you copy, save, or pin with \(hotkey) show up here.", isEnglish: isEnglish)
        case .turnedOff:
            return L10n.t("开启截图历史后，复制、保存或贴图的截图会出现在这里。", "Turn history on, and captures you copy, save, or pin show up here.", isEnglish: isEnglish)
        }
    }
}

/// Why the history window has nothing to show.
enum HistoryEmptyReason: Equatable {
    /// There are entries, but none fits the search and filter.
    case noMatch
    case noneYet
    /// No entries, and none will come until history is turned on.
    case turnedOff

    init(itemCount: Int, isHistoryEnabled: Bool) {
        if itemCount > 0 {
            self = .noMatch
        } else {
            self = isHistoryEnabled ? .noneYet : .turnedOff
        }
    }
}

private struct HistoryItemCard: View {
    let item: ScreenshotHistoryItem
    /// Shown at once when the thumbnail is already decoded; otherwise `loadThumbnail` fetches it.
    let cachedThumbnail: NSImage?
    let loadThumbnail: (@escaping (NSImage?) -> Void) -> Void
    let imageURL: URL
    let thumbnailHeight: CGFloat
    let isSelected: Bool
    let isEnglish: Bool
    let onSelect: () -> Void
    let onOpen: () -> Void
    let onCopy: () -> Void
    let onReEdit: () -> Void
    let onRePin: () -> Void
    let onSaveOrReveal: () -> Void
    let onEditNote: () -> Void
    let onDelete: () -> Void

    @State private var isHovered = false
    @State private var loadedThumbnail: NSImage? = nil

    private var thumbnail: NSImage? { cachedThumbnail ?? loadedThumbnail }

    private var borderColor: Color {
        if isSelected { return .accentColor }
        return isHovered ? Color.accentColor.opacity(0.45) : Color.primary.opacity(0.08)
    }

    /// What VoiceOver reads when it enters the card, so one entry's buttons are told from the next's.
    private var accessibilitySummary: String {
        [
            item.displaySourceName(isEnglish: isEnglish),
            HistoryDateText.string(for: item.createdAt, isEnglish: isEnglish),
            item.dimensionText,
            item.note,
        ].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Thumbnail Preview
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.black.opacity(0.08))
                    .frame(height: thumbnailHeight)
                    .overlay {
                        if let thumb = thumbnail {
                            Image(nsImage: thumb)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .padding(6)
                        } else {
                            Image(systemName: "photo")
                                .font(.system(size: 24))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .onAppear {
                        guard thumbnail == nil else { return }
                        loadThumbnail { image in
                            loadedThumbnail = image
                        }
                    }
                    .onDrag {
                        // Drop into Finder, Mail, chat apps, and so on as a PNG file.
                        NSItemProvider(contentsOf: imageURL) ?? NSItemProvider()
                    }
                    .help(L10n.t(
                        "双击编辑，按空格预览，可直接拖到其他应用",
                        "Double-click to edit, press Space to preview, or drag into another app",
                        isEnglish: isEnglish
                    ))

                HStack(spacing: 4) {
                    Text(item.dimensionText)
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2.5)
                        .background(Color.black.opacity(0.62), in: Capsule())

                    if item.hasAnnotations {
                        Label("\(item.annotations.count)", systemImage: "pencil.and.outline")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2.5)
                            .background(Color.accentColor.opacity(0.88), in: Capsule())
                    }
                }
                .padding(7)
            }

            // Metadata Row
            HStack(spacing: 6) {
                Image(systemName: item.actionKind.symbol)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Text(item.displaySourceName(isEnglish: isEnglish))
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer()
                Text(HistoryDateText.string(for: item.createdAt, isEnglish: isEnglish))
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .help(HistoryDateText.fullString(for: item.createdAt, isEnglish: isEnglish))
            }

            if !item.note.isEmpty {
                Label(item.note, systemImage: "note.text")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .help(item.note)
            }

            // Quick Action Row
            HStack(spacing: 6) {
                Button(action: onCopy) {
                    Label(L10n.t("复制", "Copy", isEnglish: isEnglish), systemImage: "doc.on.doc")
                        .font(.system(size: 11, weight: .medium))
                }
                .controlSize(.small)

                Button(action: onReEdit) {
                    Label(L10n.t("编辑", "Edit", isEnglish: isEnglish), systemImage: "pencil.and.outline")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)

                Button(action: onRePin) {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 11))
                }
                .controlSize(.small)
                .iconHelp(L10n.t("重新贴图", "Pin Again", isEnglish: isEnglish))

                Button(action: onSaveOrReveal) {
                    Image(systemName: item.savedFilePath != nil ? "folder" : "square.and.arrow.down")
                        .font(.system(size: 11))
                }
                .controlSize(.small)
                .iconHelp(item.savedFilePath != nil
                      ? L10n.t("在访达中显示", "Show in Finder", isEnglish: isEnglish)
                      : L10n.t("保存到文件", "Save to File", isEnglish: isEnglish))

                Spacer(minLength: 0)

                Button(role: .destructive, action: onDelete) {
                    Image(systemName: "trash")
                        .font(.system(size: 11))
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .iconHelp(L10n.t("删除", "Delete", isEnglish: isEnglish))
            }
        }
        .padding(10)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(borderColor, lineWidth: isSelected ? 2 : 1)
        )
        .shadow(color: .black.opacity(isHovered ? 0.10 : 0.04), radius: isHovered ? 8 : 3, y: 2)
        .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .onTapGesture(count: 2, perform: onOpen)
        .onTapGesture(perform: onSelect)
        .onHover { isHovered = $0 }
        .contextMenu {
            Button(L10n.t("复制", "Copy", isEnglish: isEnglish), action: onCopy)
            Button(L10n.t("编辑", "Edit", isEnglish: isEnglish), action: onReEdit)
            Button(L10n.t("重新贴图", "Pin Again", isEnglish: isEnglish), action: onRePin)
            Button(item.savedFilePath != nil
                   ? L10n.t("在访达中显示", "Show in Finder", isEnglish: isEnglish)
                   : L10n.t("保存到文件", "Save to File", isEnglish: isEnglish),
                   action: onSaveOrReveal)
            Divider()
            Button(item.note.isEmpty
                   ? L10n.t("添加备注…", "Add Note…", isEnglish: isEnglish)
                   : L10n.t("编辑备注…", "Edit Note…", isEnglish: isEnglish),
                   action: onEditNote)
            Divider()
            Button(L10n.t("删除", "Delete", isEnglish: isEnglish), role: .destructive, action: onDelete)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilitySummary)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// When a capture was taken, in the interface language: "Today 14:03", "Yesterday 09:12",
/// "Dec 3 10:00", and the year once it is not the current one. Formatters are cached because
/// every card asks while the history scrolls.
enum HistoryDateText {
    private static var formatters: [String: DateFormatter] = [:]

    private static func formatter(template: String, isEnglish: Bool) -> DateFormatter {
        let key = "\(template)|\(isEnglish)|\(L10n.isTraditionalChinese)"
        if let cached = formatters[key] { return cached }
        let f = DateFormatter()
        f.locale = Locale(identifier: isEnglish ? "en_US" : (L10n.isTraditionalChinese ? "zh_Hant" : "zh_Hans"))
        f.setLocalizedDateFormatFromTemplate(template)
        formatters[key] = f
        return f
    }

    static func string(for date: Date, isEnglish: Bool, now: Date = Date(), calendar: Calendar = .current) -> String {
        let time = formatter(template: "jjmm", isEnglish: isEnglish).string(from: date)
        if calendar.isDate(date, inSameDayAs: now) {
            return L10n.t("今天 \(time)", "Today \(time)", isEnglish: isEnglish)
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
            return L10n.t("昨天 \(time)", "Yesterday \(time)", isEnglish: isEnglish)
        }
        let sameYear = calendar.component(.year, from: date) == calendar.component(.year, from: now)
        return formatter(template: sameYear ? "MMMdjjmm" : "yMMMd", isEnglish: isEnglish).string(from: date)
    }

    /// The heading a capture falls under in the history window.
    static func sectionTitle(for date: Date, isEnglish: Bool, now: Date = Date(), calendar: Calendar = .current) -> String {
        if calendar.isDate(date, inSameDayAs: now) {
            return L10n.t("今天", "Today", isEnglish: isEnglish)
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
            return L10n.t("昨天", "Yesterday", isEnglish: isEnglish)
        }
        if let weekAgo = calendar.date(byAdding: .day, value: -7, to: calendar.startOfDay(for: now)), date >= weekAgo {
            return L10n.t("过去 7 天", "Previous 7 Days", isEnglish: isEnglish)
        }
        if let monthAgo = calendar.date(byAdding: .day, value: -30, to: calendar.startOfDay(for: now)), date >= monthAgo {
            return L10n.t("过去 30 天", "Previous 30 Days", isEnglish: isEnglish)
        }
        let sameYear = calendar.component(.year, from: date) == calendar.component(.year, from: now)
        return formatter(template: sameYear ? "MMMM" : "yMMMM", isEnglish: isEnglish).string(from: date)
    }

    static func fullString(for date: Date, isEnglish: Bool) -> String {
        formatter(template: "yMMMdjjmm", isEnglish: isEnglish).string(from: date)
    }
}

/// Entries under one date heading in the history window.
struct HistoryDateSection<Item: Identifiable>: Identifiable {
    let title: String
    let items: [Item]
    var id: String { title }

    /// Groups entries (newest first) under Today, Yesterday, This Week, This Month, then
    /// one heading per month ("November 2026"), and per year once it is not the current one.
    static func group(
        _ items: [Item],
        date: (Item) -> Date,
        isEnglish: Bool,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [HistoryDateSection<Item>] {
        var titles: [String] = []
        var buckets: [String: [Item]] = [:]
        for item in items {
            let title = HistoryDateText.sectionTitle(for: date(item), isEnglish: isEnglish, now: now, calendar: calendar)
            if buckets[title] == nil {
                titles.append(title)
            }
            buckets[title, default: []].append(item)
        }
        return titles.map { HistoryDateSection(title: $0, items: buckets[$0] ?? []) }
    }
}

/// Where ↑ and ↓ go in a grid whose sections each start on a new row, and what a ⇧ range covers.
enum HistoryGridNavigation {
    /// Everything from `anchor` to `lead` in display order, whichever comes first; nil when either
    /// is not shown (filtered out or deleted).
    static func range(in ids: [UUID], from anchor: UUID, to lead: UUID) -> Set<UUID>? {
        guard let from = ids.firstIndex(of: anchor), let to = ids.firstIndex(of: lead) else { return nil }
        return Set(ids[min(from, to)...max(from, to)])
    }

    /// The flat index one row down (or up) from `index`, keeping the column where it can.
    static func verticalTarget(from index: Int, down: Bool, sectionSizes: [Int], columns: Int) -> Int {
        let columns = max(1, columns)
        var start = 0
        for (section, size) in sectionSizes.enumerated() {
            guard index < start + size else {
                start += size
                continue
            }
            let local = index - start
            let row = local / columns
            let column = local % columns
            let lastRow = (size - 1) / columns
            if down {
                if row < lastRow {
                    return start + min(local + columns, size - 1)
                }
                guard section + 1 < sectionSizes.count, sectionSizes[section + 1] > 0 else { return index }
                return start + size + min(column, sectionSizes[section + 1] - 1)
            } else {
                if row > 0 {
                    return index - columns
                }
                guard section > 0, sectionSizes[section - 1] > 0 else { return index }
                let previous = sectionSizes[section - 1]
                let previousStart = start - previous
                let lastRowStart = ((previous - 1) / columns) * columns
                return previousStart + min(lastRowStart + column, previous - 1)
            }
        }
        return index
    }
}

/// File names for exported history entries: "2026-12-16 at 14.03.27", sortable and Finder-safe.
enum HistoryExportName {
    static func timestamp(for date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        return f.string(from: date)
    }
}
