import Foundation

/// 退出后保留标签页和未保存的内容，只存在本机 App 自己的空间里。
@MainActor enum Session {
    private struct Entry: Codable {
        var id: UUID
        var bookmark: Data?
        var name: String?
        var dirty: Bool
        var format: TextFormat
        var baseEncoding: FileEncoding?
        var uniform: Bool
        var caret: Int
    }
    private struct Index: Codable { var current: UUID; var entries: [Entry] }

    private(set) static var currentID: UUID?

    private static let folder: URL = {
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("session", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()
    private static var index: URL { folder.appendingPathComponent("index.json") }
    private static func textFile(_ id: UUID) -> URL { folder.appendingPathComponent("\(id).text") }
    private static func baseFile(_ id: UUID) -> URL { folder.appendingPathComponent("\(id).base") }

    static func save(_ docs: [Doc], current: UUID) {
        var keep: Set<String> = [index.lastPathComponent]
        var entries: [Entry] = []
        for doc in docs where !doc.isPristine {
            if doc.isDirty {
                keep.insert(textFile(doc.id).lastPathComponent)
                if doc.base != nil { keep.insert(baseFile(doc.id).lastPathComponent) }
                if doc.needsBackup {
                    do {
                        try Data(doc.text.utf8).write(to: textFile(doc.id), options: .atomic)
                        try doc.base?.data.write(to: baseFile(doc.id), options: .atomic)
                        doc.needsBackup = false
                    } catch { NSLog("备份未保存内容失败：\(error)") }
                }
            }
            entries.append(Entry(id: doc.id, bookmark: doc.bookmark, name: doc.url?.lastPathComponent, dirty: doc.isDirty,
                                 format: doc.format, baseEncoding: doc.base?.format.encoding, uniform: doc.uniformEndings,
                                 caret: doc.editor.selectedRange.location))
        }
        do {
            try JSONEncoder().encode(Index(current: current, entries: entries)).write(to: index, options: .atomic)
        } catch {
            NSLog("保存会话失败：\(error)")
            return
        }
        for name in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] where !keep.contains(name) {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
        }
    }

    static func load() -> [Doc] {
        guard let data = try? Data(contentsOf: index), let saved = try? JSONDecoder().decode(Index.self, from: data) else { return [] }
        currentID = saved.current
        return saved.entries.compactMap { entry in
            let doc = Doc(id: entry.id)
            doc.bookmark = entry.bookmark
            doc.url = entry.bookmark.flatMap(Files.resolve)
            guard entry.dirty else { return doc.url == nil ? nil : doc }   // 内容由 NoteModel 再读
            guard let text = try? Data(contentsOf: textFile(entry.id)) else { return nil }
            let base = (try? Data(contentsOf: baseFile(entry.id))).flatMap { bytes in
                entry.baseEncoding.flatMap { try? TextCodec.decode(bytes, as: $0) }
            }
            let string = String(decoding: text, as: UTF8.self)
            doc.restore(text: string, format: entry.format, base: base, uniform: entry.uniform)
            doc.editor.selectedRange = NSRange(location: min(entry.caret, (string as NSString).length), length: 0)
            return doc
        }
    }
}
