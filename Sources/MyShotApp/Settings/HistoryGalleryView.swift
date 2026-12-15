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
    @State private var selectedFilter: HistoryFilter = .all
    @State private var showClearConfirm: Bool = false

    private var isEnglish: Bool { configStore.isEnglish }
    private var isHistoryEnabled: Bool { configStore.config.history_enabled }

    private var filtered: [ScreenshotHistoryItem] {
        historyStore.filteredItems(query: searchText, filter: selectedFilter)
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
                        L10n.t("按应用名、尺寸、日期或备注检索…", "Search by app, dimensions, date, or note…", isEnglish: isEnglish),
                        text: $searchText
                    )
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5))
                    if !searchText.isEmpty {
                        Button {
                            searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(Color.primary.opacity(0.10), lineWidth: 1)
                )

                Picker("", selection: $selectedFilter) {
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
                         ? L10n.t("记录已开启", "Enabled", isEnglish: isEnglish)
                         : L10n.t("已禁用", "Disabled", isEnglish: isEnglish))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(isHistoryEnabled ? .primary : .secondary)
                }
                .toggleStyle(.switch)
                .controlSize(.small)
                .help(L10n.t("手动开启或禁用本地截图历史自动归档", "Enable or disable automatic local screenshot history archiving", isEnglish: isEnglish))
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
                        "历史画廊记录已禁用：新截图将不再自动保存至历史记录（已有记录仍可查看、编辑或清理）。",
                        "History recording is disabled: new captures will not be archived automatically (existing items remain accessible).",
                        isEnglish: isEnglish
                    ))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    Spacer()
                    Button(L10n.t("立即开启", "Enable", isEnglish: isEnglish)) {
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
                ScrollView {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 220, maximum: 280), spacing: 14)],
                        spacing: 14
                    ) {
                        ForEach(filtered) { item in
                            HistoryItemCard(
                                item: item,
                                thumbnail: historyStore.thumbnail(for: item),
                                isEnglish: isEnglish,
                                onCopy: { onCopy(item) },
                                onReEdit: { onReEdit(item) },
                                onRePin: { onRePin(item) },
                                onSaveOrReveal: { onSaveOrReveal(item) },
                                onDelete: { historyStore.delete(id: item.id) }
                            )
                        }
                    }
                    .padding(18)
                }
                .background(Color(nsColor: .windowBackgroundColor))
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
                        "\(historyStore.items.count) items • \(historyStore.formattedDiskUsage) on disk",
                        isEnglish: isEnglish
                    ))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                }

                Spacer()

                Button(role: .destructive) {
                    showClearConfirm = true
                } label: {
                    Label(
                        L10n.t("一键清理", "Clear All", isEnglish: isEnglish),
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
        .alert(
            L10n.t("清空所有截图历史？", "Clear All Screenshot History?", isEnglish: isEnglish),
            isPresented: $showClearConfirm
        ) {
            Button(L10n.t("取消", "Cancel", isEnglish: isEnglish), role: .cancel) {}
            Button(L10n.t("确认清空", "Clear All", isEnglish: isEnglish), role: .destructive) {
                historyStore.clearAll()
            }
        } message: {
            Text(L10n.t(
                "将删除画廊中的所有本地历史缓存图片（不会影响您已主动保存到桌面或自定义目录的文件）。",
                "Deletes all cached history items from the local gallery. Files already saved to your Desktop or custom folder are untouched.",
                isEnglish: isEnglish
            ))
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: searchText.isEmpty ? "photo.on.rectangle.angled" : "magnifyingglass")
                .font(.system(size: 36))
                .foregroundStyle(.secondary.opacity(0.65))
            Text(searchText.isEmpty
                 ? L10n.t("暂无本地截图历史", "No Screenshot History Yet", isEnglish: isEnglish)
                 : L10n.t("未找到匹配的截图", "No Matching Screenshots", isEnglish: isEnglish))
                .font(.system(size: 14, weight: .semibold))
            Text(searchText.isEmpty
                 ? L10n.t("按 ⌥A 完成任意截图、贴图或保存后，将自动归档到这里，支持随时二次编辑与重新贴图。", "Screenshots you copy, save, or pin with ⌥A appear here automatically for instant re-editing and re-pinning.", isEnglish: isEnglish)
                 : L10n.t("尝试更换关键词或切换上方筛选条件。", "Try a different search keyword or switch the filter above.", isEnglish: isEnglish))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

private struct HistoryItemCard: View {
    let item: ScreenshotHistoryItem
    let thumbnail: NSImage?
    let isEnglish: Bool
    let onCopy: () -> Void
    let onReEdit: () -> Void
    let onRePin: () -> Void
    let onSaveOrReveal: () -> Void
    let onDelete: () -> Void

    @State private var isHovered = false

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MM-dd HH:mm"
        return f
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Thumbnail Preview
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.black.opacity(0.08))
                    .frame(height: 132)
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
                Text(item.sourceAppName)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer()
                Text(HistoryItemCard.timeFormatter.string(from: item.createdAt))
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(.secondary)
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
                .help(L10n.t("重新贴图到桌面", "Re-Pin to Screen", isEnglish: isEnglish))

                Button(action: onSaveOrReveal) {
                    Image(systemName: item.savedFilePath != nil ? "folder" : "square.and.arrow.down")
                        .font(.system(size: 11))
                }
                .controlSize(.small)
                .help(item.savedFilePath != nil
                      ? L10n.t("在访达中显示", "Reveal in Finder", isEnglish: isEnglish)
                      : L10n.t("保存到文件", "Save to File", isEnglish: isEnglish))

                Spacer(minLength: 0)

                Button(role: .destructive, action: onDelete) {
                    Image(systemName: "trash")
                        .font(.system(size: 11))
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .help(L10n.t("删除此条记录", "Delete Item", isEnglish: isEnglish))
            }
        }
        .padding(10)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(isHovered ? Color.accentColor.opacity(0.45) : Color.primary.opacity(0.08), lineWidth: 1)
        )
        .shadow(color: .black.opacity(isHovered ? 0.10 : 0.04), radius: isHovered ? 8 : 3, y: 2)
        .onHover { isHovered = $0 }
    }
}
