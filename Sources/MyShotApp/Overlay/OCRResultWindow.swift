import AppKit
import SwiftUI

final class OCRResultState: ObservableObject {
    @Published var text: String {
        didSet {
            // Editing the merged text keeps the edit: it becomes the text to work from, and the
            // lines it was merged from are no longer offered back (restoring them would drop it).
            if mergeLines, text != mergedText {
                mergeLines = false
            }
        }
    }
    @Published var isLoading: Bool
    @Published private(set) var mergeLines: Bool = false
    @Published var copiedToast: Bool = false
    /// Changing it reads the image again in the new language.
    @Published var language: OCRLanguage = OCRLanguage.lastUsed {
        didSet {
            guard language != oldValue else { return }
            OCRLanguage.lastUsed = language
            onLanguageChange?(language)
        }
    }
    /// The source image beside the text, to check what was read.
    @Published var showsSource: Bool = false {
        didSet { if showsSource != oldValue { onShowsSourceChange?(showsSource) } }
    }
    var onLanguageChange: ((OCRLanguage) -> Void)?
    /// Reads the image once more in the same language, after that failed.
    var onRetry: (() -> Void)?
    var onShowsSourceChange: ((Bool) -> Void)?

    /// The text as it was when lines were merged, including edits made before merging.
    private var textBeforeMerge = ""
    private var mergedText = ""
    /// The text as the last recognition returned it, to tell whether it was edited since.
    private var recognizedText: String
    /// Edited text that reading the image again replaced, offered back until it is restored.
    @Published private(set) var replacedEdits: String?

    init(initialText: String = "", isLoading: Bool = true) {
        self.text = initialText
        self.recognizedText = initialText
        self.isLoading = isLoading
    }

    /// Whether there is text to copy or merge; spaces and line breaks alone count as none.
    var hasText: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Texts that were copied since the image was read, which closing the window does not lose.
    private var copiedTexts: Set<String> = []

    /// Text corrected by hand and not copied since, which closing the window would lose: what is
    /// shown, or else edits that reading the image again replaced. Merged lines alone do not count.
    var uncopiedEdits: String? {
        let current = mergeLines ? textBeforeMerge : text
        if hasText, current != recognizedText, copiedTexts.isDisjoint(with: [text, current]) {
            return text
        }
        if let replacedEdits, !copiedTexts.contains(replacedEdits) {
            return replacedEdits
        }
        return nil
    }

    /// Call when the text was copied. Replaced edits that are still on offer were passed over then.
    func markCopied() {
        copiedTexts.formUnion([text, mergeLines ? textBeforeMerge : text])
        if let replacedEdits { copiedTexts.insert(replacedEdits) }
    }

    /// Copies all the text and shows whether that worked. Returns false when it did not, so the
    /// window, which may be the only place the text is, stays open.
    func copyAll(using copy: (String) -> Bool = { ClipboardService.copyText($0) }) -> Bool {
        let ok = copy(text)
        if ok { markCopied() }
        flash(copied: ok)
        return ok
    }

    /// Whether the last copy failed, shown for a moment in place of "Copied".
    @Published private(set) var copyFailed = false
    private var copiedGeneration = 0

    /// Shows "Copied", or that it failed, for a moment; copying again restarts the moment instead of the first
    /// copy's timer hiding it early.
    func flash(copied: Bool) {
        copiedGeneration += 1
        let current = copiedGeneration
        withAnimation {
            copiedToast = copied
            copyFailed = !copied
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + (copied ? 1.5 : 4)) { [weak self] in
            guard let self, self.copiedGeneration == current else { return }
            withAnimation {
                self.copiedToast = false
                self.copyFailed = false
            }
        }
    }

    /// Whether the last recognition found no text. Deleting all the text while editing does not
    /// set it, so the editor stays to type into.
    @Published private(set) var foundNoText = false
    /// Whether the last recognition failed, which says nothing about the text in the image.
    @Published private(set) var failed = false

    /// The image could not be read. Text found before, and edits to it, stay as they are.
    func fail() {
        failed = true
        foundNoText = !hasText
        isLoading = false
    }

    func finish(with recognized: String) {
        failed = false
        // Merging lines alone is not an edit: it can be done again with one click.
        let current = mergeLines ? textBeforeMerge : text
        if current != recognizedText, hasText {
            replacedEdits = current
        }
        if replacedEdits == recognized {
            replacedEdits = nil
        }
        mergeLines = false
        text = recognized
        recognizedText = recognized
        foundNoText = recognized.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        isLoading = false
    }

    func restoreEdits() {
        guard let edits = replacedEdits else { return }
        mergeLines = false
        text = edits
        foundNoText = false
        failed = false
        replacedEdits = nil
    }

    func toggleMergeLines() {
        if mergeLines {
            mergeLines = false
            text = textBeforeMerge
        } else {
            textBeforeMerge = text
            mergedText = OCRTextMerger.merge(text)
            mergeLines = true
            text = mergedText
        }
    }
}

struct OCRResultView: View {
    @ObservedObject var state: OCRResultState
    let sourceImage: NSImage
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 10) {
                Image(systemName: "text.viewfinder")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 28, height: 28)
                    .background(Color.accentColor.gradient, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.t("识别结果", "Recognized Text"))
                        .font(.system(size: 14, weight: .semibold))
                    Text(state.isLoading
                         ? L10n.t("正在本机识别…", "Recognizing on this Mac…")
                         : state.failed
                         ? L10n.t("识别出错，没有读到新的文字", "Recognition failed, no new text was read")
                         : !state.foundNoText
                         ? L10n.t("本机识别 · \(state.text.count) 个字符，可直接修改", "Recognized on this Mac · \(state.text.count) characters, editable")
                         : L10n.t("本机识别 · 没有找到文字", "Recognized on this Mac · no text found"))
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if state.copiedToast {
                    Label(L10n.t("已复制", "Copied"), systemImage: "checkmark.circle.fill")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.green)
                        .transition(.opacity)
                }
                if state.copyFailed {
                    Label(L10n.t("没能复制", "Couldn’t copy"), systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.orange)
                        .transition(.opacity)
                }
                if state.failed, !state.isLoading {
                    Button(L10n.t("重试", "Try Again")) { state.onRetry?() }
                        .controlSize(.small)
                        .help(L10n.t("重新识别这张图片", "Read the image again"))
                }
                Picker(L10n.t("语言", "Language"), selection: $state.language) {
                    ForEach(OCRLanguage.allCases) { language in
                        Text(language.displayName).tag(language)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .fixedSize()
                .help(L10n.t("识别语言：换一个会重新识别", "Text language: changing it reads the image again"))
                Toggle(isOn: $state.showsSource) {
                    Image(systemName: "photo")
                }
                .toggleStyle(.button)
                .help(L10n.t("在旁边显示原图，方便核对", "Show the image beside the text, to check it"))
                .accessibilityLabel(L10n.t("显示原图", "Show Image"))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(.bar)

            Divider()

            if state.showsSource {
                HSplitView {
                    Image(nsImage: sourceImage)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .padding(10)
                        .frame(minWidth: 200, maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color(nsColor: .underPageBackgroundColor))
                        .accessibilityLabel(L10n.t("原图", "Source image"))
                    resultArea
                        .frame(minWidth: 260)
                }
            } else {
                resultArea
            }

            if state.replacedEdits != nil, !state.isLoading {
                replacedEditsBanner
            }

            Divider()

            // Footer actions
            HStack(spacing: 10) {
                Button {
                    state.toggleMergeLines()
                } label: {
                    Label(
                        state.mergeLines ? L10n.t("恢复原换行", "Restore Lines") : L10n.t("合并换行", "Merge Lines"),
                        systemImage: "text.alignleft"
                    )
                }
                .disabled(state.isLoading || !state.hasText)

                Spacer()

                Button(L10n.t("关闭", "Close"), action: onClose)
                    .keyboardShortcut(.cancelAction)

                Button {
                    _ = state.copyAll()
                } label: {
                    Label(L10n.t("复制", "Copy"), systemImage: "doc.on.doc")
                }
                .disabled(state.isLoading || !state.hasText)

                Button {
                    if state.copyAll() { onClose() }
                } label: {
                    Text(L10n.t("复制并关闭", "Copy and Close"))
                }
                .buttonStyle(.borderedProminent)
                // ⌘↩ rather than ↩: Return must insert a line break while editing the text.
                .keyboardShortcut(.return, modifiers: .command)
                .help(L10n.t("复制全部文字并关闭 (⌘↩)", "Copy all the text and close (⌘↩)"))
                .disabled(state.isLoading || !state.hasText)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.bar)
        }
        .frame(minWidth: 460, minHeight: 340)
    }

    /// Changing the language reads the image again, which replaces text that was corrected by hand.
    private var replacedEditsBanner: some View {
        HStack(spacing: 10) {
            Text(L10n.t("重新识别替换了你修改过的文字", "Reading the image again replaced the text you edited"))
                .font(.system(size: 11.5))
            Spacer()
            Button(L10n.t("恢复修改", "Restore Edits")) {
                state.restoreEdits()
            }
            .controlSize(.small)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 7)
        .background(Color.accentColor.opacity(0.10))
    }

    @ViewBuilder
    private var resultArea: some View {
        if state.isLoading {
            VStack(spacing: 12) {
                ProgressView()
                    .controlSize(.regular)
                Text(L10n.t("正在本机识别…", "Recognizing on this Mac…"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if state.foundNoText {
            VStack(spacing: 10) {
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.system(size: 36))
                    .foregroundStyle(.tertiary)
                Text(state.failed ? L10n.t("识别出错", "Recognition Failed") : L10n.t("未识别到文字", "No Text Detected"))
                    .font(.headline)
                    .foregroundStyle(.secondary)
                // The language menu is right above: a wrong language is a common reason.
                Text(state.failed
                     ? L10n.t("点上方的“重试”，或换一种识别语言", "Click Try Again above, or choose another text language")
                     : L10n.t("试试换一种识别语言，或框选更清晰的文字", "Try another text language, or select clearer text"))
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            TextEditor(text: $state.text)
                .font(.system(size: 13.5))
                .scrollContentBackground(.hidden)
                .padding(14)
                .background(Color(nsColor: .textBackgroundColor))
        }
    }
}

/// Hands on the first text read from an image, once. It is kept by the reading itself rather than
/// by the window, so text is still handed on when the window is closed before the reading ends, or
/// when only a second language finds any.
final class OCRFirstText {
    private var report: ((String) -> Void)?
    /// Counts readings; a slower earlier one counts for nothing once another has begun.
    private var latest = 0

    init(report: ((String) -> Void)?) {
        self.report = report
    }

    func beginReading() -> Int {
        latest += 1
        return latest
    }

    func isLatest(_ reading: Int) -> Bool { reading == latest }

    func finish(_ reading: Int, with text: String) {
        guard isLatest(reading), let report,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        self.report = nil
        report(text)
    }
}

final class OCRResultWindowController: NSObject, NSWindowDelegate {
    private let window: NSWindow
    private let state: OCRResultState
    private let onClose: () -> Void
    private let cgImage: CGImage
    private let firstText: OCRFirstText

    /// Every window on screen. One with edits that were not copied stays open when text is read
    /// from another image, and is then kept here alone.
    private static var openWindows: [OCRResultWindowController] = []
    /// The owner has a newer window: closing this one no longer concerns them.
    private var isReplaced = false

    static var withUncopiedEdits: [OCRResultWindowController] {
        openWindows.filter { $0.state.uncopiedEdits != nil }
    }

    /// - Parameter onRecognized: called once with the first text found, in whichever language it
    ///   was read; not called when there is none. The window may be closed by then.
    init(cgImage: CGImage, onRecognized: ((String) -> Void)? = nil, onClose: @escaping () -> Void) {
        let state = OCRResultState(isLoading: true)
        self.state = state
        self.onClose = onClose
        self.cgImage = cgImage
        self.firstText = OCRFirstText(report: onRecognized)

        let screen = ScreenCaptureService.screenUnderCursor()
        let sf = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1200, height: 800)
        let size = NSSize(width: 500, height: 380)
        // Beside the ones still open, which it would cover exactly.
        let offset = CGFloat(min(OCRResultWindowController.openWindows.count, 6)) * 26
        let rect = NSRect(
            x: sf.midX - size.width * 0.5 + offset,
            y: sf.midY - size.height * 0.5 - offset,
            width: size.width,
            height: size.height
        )

        let win = NSWindow(
            contentRect: rect,
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.title = L10n.t("识别文字", "Recognize Text")
        win.titleVisibility = .hidden
        win.titlebarAppearsTransparent = true
        win.level = .floating
        win.isReleasedWhenClosed = false
        self.window = win
        super.init()
        // The title-bar close button and ⌘W end the session like the Close button does.
        win.delegate = self
        Self.openWindows.append(self)

        let sourceImage = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
        let view = OCRResultView(state: state, sourceImage: sourceImage) { [weak self] in
            self?.requestClose()
        }
        win.contentView = NSHostingView(rootView: view)
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        state.onLanguageChange = { [weak self] _ in self?.recognize() }
        state.onRetry = { [weak self] in self?.recognize() }
        state.onShowsSourceChange = { [weak win] shows in
            // Room for the image beside the text, grown around the window's center.
            guard shows, let win, win.frame.width < 780 else { return }
            var frame = win.frame
            frame.origin.x -= (780 - frame.width) * 0.5
            frame.size.width = 780
            win.setFrame(frame, display: true, animate: true)
        }
        recognize()
    }

    private func recognize() {
        let firstText = self.firstText
        let reading = firstText.beginReading()
        let image = cgImage
        let language = state.language
        state.isLoading = true
        Task { @MainActor [weak self] in
            let text = await OCRService.recognizeText(in: image, language: language)
            firstText.finish(reading, with: text ?? "")
            guard let self, firstText.isLatest(reading) else { return }
            if let text {
                self.state.finish(with: text)
            } else {
                self.state.fail()
            }
        }
    }

    /// The Close button and Esc.
    private func requestClose() {
        guard state.uncopiedEdits == nil else {
            askBeforeClosing()
            return
        }
        window.orderOut(nil)
        endSession()
    }

    /// The title-bar close button and ⌘W.
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard state.uncopiedEdits != nil else { return true }
        askBeforeClosing()
        return false
    }

    func windowWillClose(_ notification: Notification) {
        // Deferred: this controller (and with it the window) is dropped, which must not happen
        // while the window is still closing.
        DispatchQueue.main.async { self.endSession() }
    }

    private func askBeforeClosing() {
        guard window.attachedSheet == nil else { return }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L10n.t("修改过的文字还没有复制", "The Text You Edited Was Not Copied")
        alert.informativeText = L10n.t("现在关闭，这些修改会丢失。", "Closing now loses your edits.")
        alert.addButton(withTitle: L10n.t("复制并关闭", "Copy and Close"))
        let discard = alert.addButton(withTitle: L10n.t("放弃修改", "Discard Edits"))
        discard.hasDestructiveAction = true
        alert.addButton(withTitle: L10n.t("取消", "Cancel")).keyEquivalent = "\u{1b}"
        alert.beginSheetModal(for: window) { response in
            switch response {
            case .alertFirstButtonReturn:
                if let edits = self.state.uncopiedEdits, !ClipboardService.copyText(edits) {
                    // Closing now would lose them after all.
                    self.state.flash(copied: false)
                    return
                }
            case .alertSecondButtonReturn:
                break
            default:
                return
            }
            self.window.orderOut(nil)
            self.endSession()
        }
    }

    private func endSession() {
        Self.openWindows.removeAll { $0 === self }
        if !isReplaced { onClose() }
    }

    func bringToFront() {
        window.makeKeyAndOrderFront(nil)
    }

    /// Text is being read from another image, in a new window. This one makes room for it, unless
    /// that would lose edits.
    func close() {
        isReplaced = true
        guard state.uncopiedEdits == nil else { return }
        window.orderOut(nil)
        Self.openWindows.removeAll { $0 === self }
    }
}
