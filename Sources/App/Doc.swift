import AppKit
import NotepadCore
import Observation

/// 一个标签页：自带文本框和撤销记录，切换标签时互不影响。
@MainActor @Observable final class Doc: NSObject, Identifiable, NSTextViewDelegate {
    let id: UUID
    var url: URL?
    private(set) var format = TextFormat()
    private(set) var isDirty = false
    private(set) var stats = TextStats()

    /// 上次打开或保存时磁盘上的内容
    @ObservationIgnored private(set) var base: DecodedText?
    @ObservationIgnored private var savedText: NSString = ""
    @ObservationIgnored private var savedFormat = TextFormat()
    /// 用户主动选过换行符后，不再逐行保留混用的换行
    @ObservationIgnored private(set) var uniformEndings = false
    @ObservationIgnored var needsBackup = false

    @ObservationIgnored let editor: EditorTextView
    @ObservationIgnored let scroll = NSScrollView()
    @ObservationIgnored private let undo = UndoManager()
    @ObservationIgnored var onChange: () -> Void = {}

    init(id: UUID = UUID()) {
        self.id = id
        editor = EditorTextView.make()
        super.init()
        scroll.documentView = editor
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
        editor.delegate = self
    }

    var text: String { editor.string }
    var isPristine: Bool { url == nil && !isDirty && editor.string.isEmpty }

    var title: String {
        if let url { return url.lastPathComponent }
        return stats.characters == 0 ? "无标题" : firstLine
    }

    private var firstLine: String {
        let line = (editor.string as NSString).substring(to: min(200, (editor.string as NSString).length))
            .split(whereSeparator: \.isNewline).first.map(String.init)?
            .trimmingCharacters(in: .whitespaces) ?? ""
        let safe = String(line.map { "/:\\*?\"<>|".contains($0) ? " " : $0 }.prefix(30))
        return safe.isEmpty ? "无标题" : safe
    }

    // MARK: 内容

    func load(_ decoded: DecodedText, url: URL) {
        self.url = url
        editor.string = decoded.text
        undo.removeAllActions()
        editor.setSelectedRange(NSRange(location: 0, length: 0))
        markSaved(decoded, format: decoded.format)
    }

    func markSaved(_ decoded: DecodedText, format: TextFormat) {
        base = decoded
        self.format = format
        savedFormat = format
        // NSTextView.string 可能直接引用正在编辑的缓冲区，必须复制，否则永远判断为“没改过”
        savedText = (editor.string as NSString).copy() as! NSString
        uniformEndings = false
        refresh()
    }

    func encoded(as encoding: FileEncoding? = nil) throws -> Data {
        var target = format
        if let encoding { target.encoding = encoding }
        return try TextCodec.encode(text, format: target, base: uniformEndings ? nil : base)
    }

    func setEncoding(_ encoding: FileEncoding) { format.encoding = encoding; refresh() }

    func setLineEnding(_ ending: LineEnding) {
        if ending != format.lineEnding || base?.mixedEndings != nil { uniformEndings = true }
        format.lineEnding = ending
        refresh()
    }

    /// 恢复上次没保存的内容
    func restore(text: String, format: TextFormat, base: DecodedText?, uniform: Bool) {
        editor.string = text
        self.base = base
        savedText = (base?.text ?? "") as NSString
        savedFormat = base?.format ?? TextFormat()
        self.format = format
        uniformEndings = uniform
        refresh()
    }

    private func refresh() {
        isDirty = format != savedFormat || (uniformEndings && base?.mixedEndings != nil)
            || !savedText.isEqual(to: editor.string)
        needsBackup = true
        updateStats()
        onChange()
    }

    private func updateStats() {
        let new = TextStats(text: editor.string as NSString, selection: editor.selectedRange())
        if new != stats { stats = new }
    }

    // MARK: 外观

    func apply(_ prefs: Prefs, zoom: Int) {
        let base = prefs.font
        let font = NSFont(descriptor: base.fontDescriptor, size: base.pointSize * CGFloat(zoom) / 100) ?? base
        if editor.font != font { editor.font = font }
        editor.isContinuousSpellCheckingEnabled = prefs.spellCheck
        editor.isAutomaticSpellingCorrectionEnabled = prefs.autocorrect
        guard let container = editor.textContainer else { return }
        scroll.hasHorizontalScroller = !prefs.wordWrap
        editor.isHorizontallyResizable = !prefs.wordWrap
        container.widthTracksTextView = prefs.wordWrap
        if prefs.wordWrap {
            let width = scroll.contentSize.width
            container.size = NSSize(width: max(width - 2 * editor.textContainerInset.width, 50), height: .greatestFiniteMagnitude)
            editor.setFrameSize(NSSize(width: width, height: editor.frame.height))
        } else {
            container.size = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        }
    }

    // MARK: 编辑

    /// 可撤销的替换
    func replace(_ range: NSRange, with string: String, select: NSRange? = nil) {
        guard editor.shouldChangeText(in: range, replacementString: string) else { return }
        editor.textStorage?.replaceCharacters(in: range, with: string)
        editor.didChangeText()
        editor.setSelectedRange(select ?? NSRange(location: range.location + (string as NSString).length, length: 0))
        editor.scrollRangeToVisible(editor.selectedRange())
    }

    func select(_ range: NSRange) {
        editor.setSelectedRange(range)
        editor.scrollRangeToVisible(range)
        if range.length > 0 { editor.showFindIndicator(for: range) }
    }

    // MARK: NSTextViewDelegate

    nonisolated func undoManager(for view: NSTextView) -> UndoManager? { MainActor.assumeIsolated { undo } }
    nonisolated func textDidChange(_ notification: Notification) { MainActor.assumeIsolated { refresh() } }
    nonisolated func textViewDidChangeSelection(_ notification: Notification) {
        MainActor.assumeIsolated { updateStats() }
    }
}

final class EditorTextView: NSTextView {
    static func make() -> EditorTextView {
        // 显式搭 TextKit 1：大文件滚动稳定，不换行模式也可靠
        let storage = NSTextStorage(), layout = NSLayoutManager()
        let container = NSTextContainer(size: NSSize(width: 600, height: CGFloat.greatestFiniteMagnitude))
        storage.addLayoutManager(layout)
        layout.addTextContainer(container)
        layout.allowsNonContiguousLayout = true
        let view = EditorTextView(frame: NSRect(x: 0, y: 0, width: 600, height: 400), textContainer: container)
        view.ownedStorage = storage
        view.isRichText = false
        view.importsGraphics = false
        view.allowsUndo = true
        view.usesFindBar = false
        view.usesFontPanel = true
        // 任何“智能”替换都会偷偷改字，全部关掉
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticTextReplacementEnabled = false
        view.isAutomaticLinkDetectionEnabled = false
        view.isAutomaticDataDetectionEnabled = false
        view.smartInsertDeleteEnabled = false
        view.isVerticallyResizable = true
        view.autoresizingMask = [.width]
        view.minSize = .zero
        view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        view.textContainerInset = NSSize(width: 6, height: 8)
        view.textColor = .textColor
        view.backgroundColor = .textBackgroundColor
        view.drawsBackground = true
        return view
    }

    private var ownedStorage: NSTextStorage?

    override func paste(_ sender: Any?) {
        guard let string = NSPasteboard.general.string(forType: .string) else { return }
        let clean = string.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        insertText(clean, replacementRange: selectedRange())
    }

    override func changeFont(_ sender: Any?) {
        guard let manager = sender as? NSFontManager else { return }
        let font = manager.convert(Prefs.shared.font)
        Prefs.shared.fontName = font.fontName
        Prefs.shared.fontSize = Double(font.pointSize)
    }

    // 把文件拖进来 = 打开，而不是插入路径
    private func files(_ info: NSDraggingInfo) -> [URL] {
        info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    }
    override var acceptableDragTypes: [NSPasteboard.PasteboardType] { super.acceptableDragTypes + [.fileURL] }
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        files(sender).isEmpty ? super.draggingEntered(sender) : .copy
    }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        files(sender).isEmpty ? super.draggingUpdated(sender) : .copy
    }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let urls = files(sender)
        if urls.isEmpty { return super.performDragOperation(sender) }
        AppDelegate.shared.open(urls, in: window)
        return true
    }
}
