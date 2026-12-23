import AppKit
import NotepadCore
import Observation
import UniformTypeIdentifiers

/// 一个窗口：标签页、查找状态和所有菜单命令
@MainActor @Observable final class WindowModel {
    private(set) var docs: [Doc] = []
    var current: Doc { didSet { focusEditor() } }
    private(set) var zoom = 100

    var showFind = false
    var showReplace = false
    var query = ""
    var replacement = ""
    var matchCase = false
    var wrapAround = true
    var findMessage = ""
    /// 每次按 ⌘F 加一，让查找框重新获得焦点
    var findFocus = 0

    @ObservationIgnored weak var window: NSWindow?

    init(docs: [Doc] = []) {
        let list = docs.isEmpty ? [Doc()] : docs
        current = list[0]
        self.docs = list
        list.forEach(adopt)
    }

    private func adopt(_ doc: Doc) {
        doc.onChange = { AppDelegate.shared.scheduleSession() }
        doc.apply(Prefs.shared, zoom: zoom)
    }

    func applyPrefs() { docs.forEach { $0.apply(Prefs.shared, zoom: zoom) } }
    func focusEditor() { DispatchQueue.main.async { [self] in window?.makeFirstResponder(current.editor) } }

    func add(_ doc: Doc) {
        if current.isPristine, doc.url != nil, let i = docs.firstIndex(where: { $0 === current }) {
            docs[i] = doc
        } else {
            docs.append(doc)
        }
        adopt(doc)
        current = doc
        AppDelegate.shared.scheduleSession()
    }

    // MARK: 命令

    func isOn(_ command: Command) -> Bool? {
        switch command {
        case .statusBar: Prefs.shared.statusBar
        case .wordWrap: Prefs.shared.wordWrap
        default: nil
        }
    }

    func isEnabled(_ command: Command) -> Bool {
        switch command {
        case .undo: current.editor.undoManager?.canUndo ?? false
        case .redo: current.editor.undoManager?.canRedo ?? false
        case .cut, .copy, .delete, .bing: current.stats.selected > 0
        case .find, .findNext, .findPrevious, .replace: current.stats.characters > 0
        default: true
        }
    }

    func perform(_ command: Command) {
        let editor = current.editor
        switch command {
        case .newTab: add(Doc())
        case .newWindow: AppDelegate.shared.newWindow()
        case .open: openPanel()
        case .save: _ = save(current)
        case .saveAs: _ = save(current, as: true)
        case .saveAll: for doc in docs where doc.isDirty { if !save(doc) { break } }
        case .pageSetup: NSPageLayout().runModal(with: .shared)
        case .print: Printing.run(current, window: window)
        case .closeTab: close(current)
        case .closeWindow: window?.performClose(nil)
        case .quit: NSApp.terminate(nil)
        case .undo: editor.undoManager?.undo()
        case .redo: editor.undoManager?.redo()
        case .cut: editor.cut(nil)
        case .copy: editor.copy(nil)
        case .paste: editor.paste(nil)
        case .delete: editor.delete(nil)
        case .selectAll: editor.selectAll(nil)
        case .bing: searchWeb()
        case .find, .replace:
            let selected = (current.text as NSString).substring(with: editor.selectedRange())
            if !selected.isEmpty, !selected.contains("\n") { query = selected }
            showReplace = command == .replace
            showFind = true
            findMessage = ""
            findFocus += 1
        case .findNext: find(backwards: false)
        case .findPrevious: find(backwards: true)
        case .goTo: goToLine()
        case .timeDate: editor.insertText(TextTools.timeDate(), replacementRange: editor.selectedRange())
        case .font:
            NSFontManager.shared.setSelectedFont(Prefs.shared.font, isMultiple: false)
            focusEditor()
            NSFontManager.shared.orderFrontFontPanel(nil)
        case .zoomIn: setZoom(zoom + 10)
        case .zoomOut: setZoom(zoom - 10)
        case .zoomReset: setZoom(100)
        case .statusBar: Prefs.shared.statusBar.toggle()
        case .wordWrap: Prefs.shared.wordWrap.toggle()
        }
    }

    private func setZoom(_ value: Int) {
        zoom = min(max(value, 10), 500)
        applyPrefs()
    }

    private func searchWeb() {
        let text = (current.text as NSString).substring(with: current.editor.selectedRange())
        var parts = URLComponents(string: "https://www.bing.com/search")!
        parts.queryItems = [URLQueryItem(name: "q", value: String(text.prefix(500)))]
        if let url = parts.url { NSWorkspace.shared.open(url) }
    }

    private func goToLine() {
        let field = NSTextField(string: String(current.stats.line))
        field.frame = NSRect(x: 0, y: 0, width: 220, height: 24)
        let alert = NSAlert()
        alert.messageText = "转到指定行"
        alert.informativeText = "行号："
        alert.accessoryView = field
        alert.addButton(withTitle: "转到")
        alert.addButton(withTitle: "取消")
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        if let start = TextTools.lineStart(field.integerValue, in: current.text as NSString) {
            current.select(NSRange(location: start, length: 0))
            focusEditor()
        } else {
            Alerts.show("行号超过了总行数")
        }
    }

    // MARK: 查找替换

    func find(backwards: Bool) {
        guard !query.isEmpty else { perform(.find); return }
        let hit = TextTools.find(query, in: current.text as NSString, from: current.editor.selectedRange(),
                                 backwards: backwards, matchCase: matchCase, wrap: wrapAround)
        findMessage = hit == nil ? "找不到“\(query)”" : ""
        if let hit { current.select(hit) }
    }

    func replaceOne() {
        let range = current.editor.selectedRange()
        if TextTools.matches(range, in: current.text as NSString, query: query, matchCase: matchCase) {
            current.replace(range, with: replacement)
        }
        find(backwards: false)
    }

    func replaceAll() {
        let text = current.text as NSString
        let result = TextTools.replaceAll(query, with: replacement, in: text, matchCase: matchCase)
        findMessage = result.count == 0 ? "找不到“\(query)”" : "已替换 \(result.count) 处"
        if result.count > 0 {
            current.replace(NSRange(location: 0, length: text.length), with: result.text,
                            select: NSRange(location: 0, length: 0))
        }
    }

    // MARK: 打开

    private func openPanel() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        if panel.runModal() == .OK { AppDelegate.shared.open(panel.urls, in: window) }
    }

    /// 返回 nil 表示读不出来（已提示用户）
    static func read(_ url: URL) -> Doc? {
        do {
            let doc = Doc()
            doc.load(TextCodec.decode(try Data(contentsOf: url)), url: url)
            if TextTools.isLog(doc.text) {
                let end = (doc.text as NSString).length
                doc.replace(NSRange(location: end, length: 0), with: "\n" + TextTools.timeDate() + "\n")
            }
            return doc
        } catch {
            Alerts.show("无法打开“\(url.lastPathComponent)”", error.localizedDescription)
            return nil
        }
    }

    func reopen(_ encoding: FileEncoding) {
        guard let url = current.url else { return }
        if current.isDirty,
           Alerts.ask("重新打开会放弃未保存的修改", "", ["重新打开", "取消"]) != 0 { return }
        do {
            current.load(try TextCodec.decode(try Data(contentsOf: url), as: encoding), url: url)
        } catch is CodecError {
            Alerts.show("这个文件不是\(encoding.title)编码", "用这种编码打开会丢失内容，所以没有切换。")
        } catch {
            Alerts.show("无法打开“\(url.lastPathComponent)”", error.localizedDescription)
        }
    }

    /// 切回本程序时，把别的程序（或网盘同步）改过的文件重新读进来；有未保存修改的不动，保存时再问。
    func reloadChangedFiles() {
        for doc in docs where !doc.isDirty {
            guard let url = doc.url, let base = doc.base, let data = try? Data(contentsOf: url), data != base.data else { continue }
            let selection = doc.editor.selectedRange()
            doc.load(TextCodec.decode(data), url: url)
            let length = (doc.text as NSString).length
            doc.editor.setSelectedRange(NSRange(location: min(selection.location, length), length: 0))
        }
    }

    // MARK: 保存

    @discardableResult func save(_ doc: Doc, as saveAs: Bool = false) -> Bool {
        var target = doc.url
        var encoding = doc.format.encoding
        if saveAs || target == nil {
            guard let choice = SavePanel.run(doc) else { return false }
            (target, encoding) = choice
        }
        guard let url = target else { return false }
        if url == doc.url, let base = doc.base, let disk = try? Data(contentsOf: url), disk != base.data {
            switch Alerts.ask("“\(url.lastPathComponent)”已被其他程序修改",
                              "继续保存会覆盖那边的修改。", ["另存为…", "覆盖", "取消"]) {
            case 0: return save(doc, as: true)
            case 1: break
            default: return false
            }
        }
        do {
            let data: Data
            do { data = try doc.encoded(as: encoding) } catch CodecError.unencodable(let character) {
                guard Alerts.ask("\(encoding.title) 存不下“\(character)”这个字符",
                                 "改用 UTF-8 保存，内容不会丢，Windows 记事本可以直接打开。",
                                 ["用 UTF-8 保存", "取消"]) == 0 else { return false }
                encoding = .utf8
                data = try doc.encoded(as: encoding)
            }
            // 直接写原文件（保留标签、权限和链接）；写之前先备份正文，写完再读回核对
            AppDelegate.shared.saveSession()
            try data.write(to: url)
            guard try Data(contentsOf: url) == data else { throw CocoaError(.fileWriteUnknown) }
            var format = doc.format
            format.encoding = encoding
            let decoded = (try? TextCodec.decode(data, as: encoding)) ?? TextCodec.decode(data)
            doc.url = url
            doc.markSaved(decoded, format: format)
            Prefs.shared.noteRecent(url)
            return true
        } catch {
            Alerts.show("没有保存成功", error.localizedDescription + "\n修改仍保留在窗口里。")
            return false
        }
    }

    // MARK: 关闭

    /// 有未保存修改时询问；返回 false 表示用户取消
    func confirmClose(_ doc: Doc) -> Bool {
        guard doc.isDirty else { return true }
        current = doc
        switch Alerts.ask("是否将更改保存到“\(doc.title)”？", "", ["保存", "不保存", "取消"]) {
        case 0: return save(doc)
        case 1: return true
        default: return false
        }
    }

    func close(_ doc: Doc) {
        guard confirmClose(doc), let i = docs.firstIndex(where: { $0 === doc }) else { return }
        if docs.count == 1 {
            // 关掉最后一个标签就关窗口；换成空白页，下次启动不会再出现它
            let blank = Doc()
            docs = [blank]
            adopt(blank)
            current = blank
            window?.close()
            return
        }
        docs.remove(at: i)
        if current === doc { current = docs[min(i, docs.count - 1)] }
        AppDelegate.shared.scheduleSession()
    }

    func select(_ doc: Doc) { current = doc }
}

@MainActor enum Alerts {
    static func show(_ title: String, _ detail: String = "") { _ = ask(title, detail, ["好"]) }

    static func ask(_ title: String, _ detail: String, _ buttons: [String]) -> Int {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        for title in buttons {
            let button = alert.addButton(withTitle: title)
            if title == "取消" { button.keyEquivalent = "\u{1b}" }
        }
        return alert.runModal().rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
    }
}

@MainActor enum SavePanel {
    static func run(_ doc: Doc) -> (URL, FileEncoding)? {
        var choices = FileEncoding.choices
        if !choices.contains(doc.format.encoding) { choices.append(doc.format.encoding) }
        let popup = NSPopUpButton()
        popup.addItems(withTitles: choices.map(\.title))
        popup.selectItem(at: choices.firstIndex(of: doc.format.encoding)!)
        let row = NSStackView(views: [NSTextField(labelWithString: "编码："), popup])
        row.edgeInsets = NSEdgeInsets(top: 10, left: 20, bottom: 10, right: 20)

        let panel = NSSavePanel()
        panel.accessoryView = row
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        panel.allowsOtherFileTypes = true
        if let url = doc.url {
            panel.nameFieldStringValue = url.lastPathComponent
            panel.directoryURL = url.deletingLastPathComponent()
        } else {
            panel.nameFieldStringValue = doc.title + ".txt"
        }
        guard panel.runModal() == .OK, var url = panel.url else { return nil }
        // 没写扩展名就补 .txt，在 Windows 上双击才能直接打开
        if url.pathExtension.isEmpty {
            url.appendPathExtension("txt")
            if FileManager.default.fileExists(atPath: url.path),
               Alerts.ask("“\(url.lastPathComponent)”已存在，要替换吗？", "", ["替换", "取消"]) != 0 { return nil }
        }
        return (url, choices[popup.indexOfSelectedItem])
    }
}
