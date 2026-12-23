import Foundation
import NotepadCore

/// 关闭程序后保留标签页和未保存的内容。放在“资源库/Application Support/云海记事本”。
@MainActor enum Session {
    private struct Entry: Codable {
        var id: UUID
        var path: String?
        var dirty: Bool
        var format: TextFormat
        var baseEncoding: FileEncoding?
        var uniform: Bool
        var caret: Int
    }

    private static let folder: URL = {
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("云海记事本/session", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()
    private static var index: URL { folder.appendingPathComponent("index.json") }
    private static func textFile(_ id: UUID) -> URL { folder.appendingPathComponent("\(id).text") }
    private static func baseFile(_ id: UUID) -> URL { folder.appendingPathComponent("\(id).base") }

    static func save(_ docs: [Doc]) {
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
            entries.append(Entry(id: doc.id, path: doc.url?.path, dirty: doc.isDirty, format: doc.format,
                                 baseEncoding: doc.base?.format.encoding, uniform: doc.uniformEndings,
                                 caret: doc.editor.selectedRange().location))
        }
        do {
            try JSONEncoder().encode(entries).write(to: index, options: .atomic)
        } catch {
            NSLog("保存会话失败：\(error)")
            return
        }
        for name in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] where !keep.contains(name) {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
        }
    }

    static func load() -> [Doc] {
        guard let data = try? Data(contentsOf: index),
              let entries = try? JSONDecoder().decode([Entry].self, from: data) else { return [] }
        return entries.compactMap { entry in
            let doc = Doc(id: entry.id)
            let url = entry.path.map { URL(fileURLWithPath: $0) }
            if entry.dirty {
                guard let text = try? Data(contentsOf: textFile(entry.id)) else { return nil }
                let base = (try? Data(contentsOf: baseFile(entry.id))).flatMap { bytes in
                    entry.baseEncoding.flatMap { try? TextCodec.decode(bytes, as: $0) }
                }
                doc.url = url
                doc.restore(text: String(decoding: text, as: UTF8.self), format: entry.format, base: base, uniform: entry.uniform)
            } else {
                guard let url, let bytes = try? Data(contentsOf: url) else { return nil }
                doc.load((try? TextCodec.decode(bytes, as: entry.format.encoding)) ?? TextCodec.decode(bytes), url: url)
            }
            doc.editor.setSelectedRange(NSRange(location: min(entry.caret, (doc.text as NSString).length), length: 0))
            return doc
        }
    }
}
