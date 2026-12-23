import Observation
import UIKit

/// 一个标签页：自带文本框和撤销记录，切换标签时互不影响。
@MainActor @Observable final class Doc: NSObject, Identifiable, UITextViewDelegate {
    let id: UUID
    var url: URL?
    /// 下次启动后凭它重新打开“文件”App 里的文件
    @ObservationIgnored var bookmark: Data?
    private(set) var format = TextFormat()
    private(set) var isDirty = false
    private(set) var stats = TextStats()
    private(set) var isEditing = false

    /// 上次打开或保存时磁盘上的内容
    @ObservationIgnored private(set) var base: DecodedText?
    @ObservationIgnored private var savedText: NSString = ""
    @ObservationIgnored private var savedFormat = TextFormat()
    /// 用户主动选过换行符后，不再逐行保留混用的换行
    @ObservationIgnored private(set) var uniformEndings = false
    @ObservationIgnored var needsBackup = false
    @ObservationIgnored let editor = EditorTextView.make()
    @ObservationIgnored var onChange: () -> Void = {}

    init(id: UUID = UUID()) {
        self.id = id
        super.init()
        editor.delegate = self
    }

    var text: String { editor.text ?? "" }
    var isPristine: Bool { url == nil && !isDirty && stats.characters == 0 }

    var title: String {
        if let url { return url.lastPathComponent }
        guard stats.characters > 0 else { return "无标题" }
        let content = text as NSString
        let line = content.substring(to: min(200, content.length)).split(whereSeparator: \.isNewline).first
            .map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        let safe = String(line.map { "/:\\*?\"<>|".contains($0) ? " " : $0 }.prefix(30))
        return safe.isEmpty ? "无标题" : safe
    }

    // MARK: 内容

    func load(_ decoded: DecodedText, url: URL, bookmark: Data?) {
        self.url = url
        self.bookmark = bookmark
        editor.text = decoded.text
        editor.undoManager?.removeAllActions()
        editor.selectedRange = NSRange(location: 0, length: 0)
        markSaved(decoded, format: decoded.format, text: decoded.text)
    }

    /// text 是写进文件的那份正文：保存期间如果又打了字，仍算未保存
    func markSaved(_ decoded: DecodedText, format: TextFormat, text: String) {
        base = decoded
        self.format = format
        savedFormat = format
        savedText = (text as NSString).copy() as! NSString
        uniformEndings = false
        refresh()
    }

    func setEncoding(_ encoding: FileEncoding) { format.encoding = encoding; refresh() }

    func setLineEnding(_ ending: LineEnding) {
        if ending != format.lineEnding || base?.mixedEndings != nil { uniformEndings = true }
        format.lineEnding = ending
        refresh()
    }

    /// 恢复上次没保存的内容
    func restore(text: String, format: TextFormat, base: DecodedText?, uniform: Bool) {
        editor.text = text
        self.base = base
        savedText = (base?.text ?? "") as NSString
        savedFormat = base?.format ?? TextFormat()
        self.format = format
        uniformEndings = uniform
        refresh()
    }

    private func refresh() {
        let dirty = format != savedFormat || (uniformEndings && base?.mixedEndings != nil) || !savedText.isEqual(to: text)
        if dirty != isDirty { isDirty = dirty }
        needsBackup = true
        updateStats()
        onChange()
    }

    private func updateStats() {
        let new = TextStats(text: text as NSString, selection: editor.selectedRange)
        if new != stats { stats = new }
    }

    func apply(_ prefs: Prefs, zoom: Int) {
        let font = prefs.font(zoom: zoom)
        if editor.font != font { editor.font = font }
        editor.setWrap(prefs.wordWrap)
        editor.spellCheckingType = prefs.spellCheck ? .yes : .no
        editor.autocorrectionType = prefs.autocorrect ? .yes : .no
    }

    // MARK: 编辑

    /// 可撤销的替换
    func replace(_ range: NSRange, with string: String, select: NSRange? = nil) {
        guard let start = editor.position(from: editor.beginningOfDocument, offset: range.location),
              let end = editor.position(from: start, offset: range.length),
              let target = editor.textRange(from: start, to: end) else { return }
        editor.replace(target, withText: string)
        let caret = select ?? NSRange(location: range.location + (string as NSString).length, length: 0)
        editor.selectedRange = caret
        editor.scrollRangeToVisible(caret)
        refresh()
    }

    func select(_ range: NSRange) {
        editor.becomeFirstResponder()   // 没有焦点时 iOS 不显示选区
        editor.selectedRange = range
        editor.scrollRangeToVisible(range)
    }

    // MARK: UITextViewDelegate

    func textViewDidChange(_ textView: UITextView) { refresh() }
    func textViewDidChangeSelection(_ textView: UITextView) { updateStats() }
    func textViewDidBeginEditing(_ textView: UITextView) { isEditing = true }
    func textViewDidEndEditing(_ textView: UITextView) { isEditing = false }
}
