import Observation
import UIKit

/// 标签页、查找状态和所有菜单命令
@MainActor @Observable final class NoteModel {
    private(set) var docs: [Doc]
    var current: Doc
    private(set) var zoom = 100
    private(set) var busy = false

    var showSettings = false
    var showFind = false
    var showReplace = false
    var query = ""
    var replacement = ""
    var matchCase = false
    var wrapAround = true
    var findMessage = ""

    @ObservationIgnored private var sessionTimer: Timer?

    init() {
        let restored = Session.load()
        let list = restored.isEmpty ? [Doc()] : restored
        docs = list
        current = list.first { $0.id == Session.currentID } ?? list[0]
        list.forEach(adopt)
        // 没改过的文件启动时不读内容，这里再从原位置读
        Task { await loadPending() }
    }

    private func adopt(_ doc: Doc) {
        doc.onChange = { [weak self] in self?.scheduleSession() }
        doc.apply(Prefs.shared, zoom: zoom)
    }

    func applyPrefs() { docs.forEach { $0.apply(Prefs.shared, zoom: zoom) } }

    func setZoom(_ value: Int) {
        zoom = min(max(value, 10), 500)
        applyPrefs()
    }

    func select(_ doc: Doc) {
        current.editor.resignFirstResponder()
        current = doc
        findMessage = ""
        scheduleSession()
    }

    func add(_ doc: Doc) {
        if current.isPristine, doc.url != nil, let i = docs.firstIndex(where: { $0 === current }) {
            docs[i] = doc
        } else {
            docs.append(doc)
        }
        adopt(doc)
        select(doc)
    }

    func newTab() {
        add(Doc())
        DispatchQueue.main.async { self.current.editor.becomeFirstResponder() }
    }

    // MARK: 打开

    func openPicker() async { await open(await Dialogs.pickFiles()) }

    func open(_ urls: [URL]) async {
        busy = true
        defer { busy = false }
        for url in urls {
            if let doc = docs.first(where: { $0.url?.standardizedFileURL == url.standardizedFileURL }) { select(doc); continue }
            do {
                let (data, bookmark) = try await Files.read(url)
                let doc = Doc()
                doc.load(TextCodec.decode(data), url: url, bookmark: bookmark)
                add(doc)
                if TextTools.isLog(doc.text) {
                    let end = (doc.text as NSString).length
                    doc.replace(NSRange(location: end, length: 0), with: "\n" + TextTools.timeDate() + "\n")
                }
            } catch {
                await Dialogs.ask("无法打开“\(url.lastPathComponent)”", error.localizedDescription)
            }
        }
    }

    private func loadPending() async {
        for doc in docs where doc.base == nil && doc.url != nil && !doc.isDirty {
            guard let url = doc.url else { continue }
            do {
                let (data, bookmark) = try await Files.read(url)
                doc.load(TextCodec.decode(data), url: url, bookmark: bookmark ?? doc.bookmark)
            } catch {
                // 文件已被移走或删除：去掉这个空标签，不让它看起来像空文件
                remove(doc)
            }
        }
    }

    func reopen(_ encoding: FileEncoding) async {
        let doc = current
        guard let url = doc.url else { return }
        if doc.isDirty, await Dialogs.ask("重新打开会放弃未保存的修改", "", ["重新打开", "取消"]) != 0 { return }
        do {
            let (data, bookmark) = try await Files.read(url)
            doc.load(try TextCodec.decode(data, as: encoding), url: url, bookmark: bookmark)
        } catch is CodecError {
            await Dialogs.ask("这个文件不是\(encoding.title)编码", "用这种编码打开会丢失内容，所以没有切换。")
        } catch {
            await Dialogs.ask("无法打开“\(url.lastPathComponent)”", error.localizedDescription)
        }
    }

    /// 切回本程序时，把网盘同步过来的新内容读进来；有未保存修改的不动，保存时再问。
    func reloadChangedFiles() async {
        for doc in docs where !doc.isDirty {
            guard let url = doc.url, let base = doc.base, let (data, bookmark) = try? await Files.read(url),
                  data != base.data, !doc.isDirty else { continue }
            let caret = doc.editor.selectedRange.location
            doc.load(TextCodec.decode(data), url: url, bookmark: bookmark ?? doc.bookmark)
            doc.editor.selectedRange = NSRange(location: min(caret, (doc.text as NSString).length), length: 0)
        }
    }

    // MARK: 保存

    /// 按当前编码生成文件内容；存不下的字符会先询问是否改用 UTF-8
    private func encoded(_ doc: Doc) async -> (data: Data, format: TextFormat, text: String)? {
        doc.editor.unmarkText()   // 输入法还没选字的拼音先定下来
        let text = doc.text
        var format = doc.format
        let base = doc.uniformEndings ? nil : doc.base
        do {
            return (try TextCodec.encode(text, format: format, base: base), format, text)
        } catch CodecError.unencodable(let character) {
            guard await Dialogs.ask("\(format.encoding.title) 存不下“\(character)”这个字符",
                                    "改用 UTF-8 保存，内容不会丢，在 Windows 上可以直接打开。",
                                    ["用 UTF-8 保存", "取消"]) == 0 else { return nil }
            format.encoding = .utf8
            guard let data = try? TextCodec.encode(text, format: format, base: base) else { return nil }
            return (data, format, text)
        } catch {
            await Dialogs.ask("没有保存成功", error.localizedDescription)
            return nil
        }
    }

    @discardableResult func save(_ doc: Doc, as saveAs: Bool = false) async -> Bool {
        guard let url = doc.url, !saveAs else { return await saveToNewPlace(doc) }
        guard let (data, format, text) = await encoded(doc) else { return false }
        busy = true
        defer { busy = false }
        if let base = doc.base, let disk = try? await Files.read(url).data, disk != base.data {
            switch await Dialogs.ask("“\(url.lastPathComponent)”已被其他程序修改",
                                     "继续保存会覆盖那边的修改。", ["另存为…", "覆盖", "取消"]) {
            case 0: return await saveToNewPlace(doc)
            case 1: break
            default: return false
            }
        }
        saveSession()
        do {
            try await Files.write(data, to: url)
            finish(doc, data, format, text)
            return true
        } catch {
            await Dialogs.ask("没有保存成功", error.localizedDescription + "\n修改仍保留在标签页里。")
            return false
        }
    }

    private func saveToNewPlace(_ doc: Doc) async -> Bool {
        guard let (data, format, text) = await encoded(doc) else { return false }
        do {
            // 没写扩展名就补 .txt，Windows 双击才会直接打开
            let name = doc.url?.lastPathComponent ?? doc.title + ".txt"
            let temporary = try Files.temporary(data, name: name)
            defer { try? FileManager.default.removeItem(at: temporary.deletingLastPathComponent()) }
            guard let url = await Dialogs.export(temporary) else { return false }
            let (written, bookmark) = try await Files.read(url)
            guard written == data else { throw CocoaError(.fileWriteUnknown) }
            doc.url = url
            doc.bookmark = bookmark
            finish(doc, data, format, text)
            return true
        } catch {
            await Dialogs.ask("没有保存成功", error.localizedDescription + "\n修改仍保留在标签页里。")
            return false
        }
    }

    private func finish(_ doc: Doc, _ data: Data, _ format: TextFormat, _ text: String) {
        let decoded = (try? TextCodec.decode(data, as: format.encoding)) ?? TextCodec.decode(data)
        doc.markSaved(decoded, format: format, text: text)
    }

    func saveAll() async { for doc in docs where doc.isDirty { if !(await save(doc)) { break } } }

    func share() async {
        let doc = current
        guard let (data, _, _) = await encoded(doc) else { return }
        do {
            Dialogs.share(try Files.temporary(data, name: doc.url?.lastPathComponent ?? doc.title + ".txt"))
        } catch {
            await Dialogs.ask("无法共享", error.localizedDescription)
        }
    }

    // MARK: 关闭

    func close(_ doc: Doc) async {
        if doc.isDirty {
            select(doc)
            switch await Dialogs.ask("是否将更改保存到“\(doc.title)”？", "", ["保存", "不保存", "取消"]) {
            case 0: guard await save(doc) else { return }
            case 1: break
            default: return
            }
        }
        remove(doc)
    }

    private func remove(_ doc: Doc) {
        guard let i = docs.firstIndex(where: { $0 === doc }) else { return }
        docs.remove(at: i)
        if docs.isEmpty {
            let blank = Doc()
            adopt(blank)
            docs = [blank]
        }
        if current === doc { current = docs[min(i, docs.count - 1)] }
        scheduleSession()
    }

    // MARK: 编辑

    func insertTimeDate() { current.replace(current.editor.selectedRange, with: TextTools.timeDate()) }

    func goToLine() async {
        guard let number = await Dialogs.number("转到指定行", current.stats.line) else { return }
        if let start = TextTools.lineStart(number, in: current.text as NSString) {
            current.select(NSRange(location: start, length: 0))
        } else {
            await Dialogs.ask("没有这一行")
        }
    }

    func searchWeb() {
        let text = (current.text as NSString).substring(with: current.editor.selectedRange)
        var parts = URLComponents(string: "https://www.bing.com/search")!
        parts.queryItems = [URLQueryItem(name: "q", value: String(text.prefix(500)))]
        if let url = parts.url { UIApplication.shared.open(url) }
    }

    // MARK: 查找替换

    func openFind(replace: Bool) {
        let picked = (current.text as NSString).substring(with: current.editor.selectedRange)
        if !picked.isEmpty, !picked.contains("\n") { query = picked }
        showReplace = replace
        showFind = true
        findMessage = ""
    }

    func find(backwards: Bool) {
        guard !query.isEmpty else { return }
        let hit = TextTools.find(query, in: current.text as NSString, from: current.editor.selectedRange,
                                 backwards: backwards, matchCase: matchCase, wrap: wrapAround)
        findMessage = hit == nil ? "找不到“\(query)”" : ""
        if let hit { current.select(hit) }
    }

    func replaceOne() {
        let range = current.editor.selectedRange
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
            current.replace(NSRange(location: 0, length: text.length), with: result.text, select: NSRange(location: 0, length: 0))
        }
    }

    // MARK: 会话

    private func scheduleSession() {
        sessionTimer?.invalidate()
        sessionTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.saveSession() }
        }
    }

    func saveSession() {
        sessionTimer?.invalidate()
        Session.save(docs, current: current.id)
    }
}
