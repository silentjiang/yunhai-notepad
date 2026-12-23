import UIKit
import UniformTypeIdentifiers

/// “文件”App 里的文件（本机、iCloud 云盘、OneDrive 等）都要先取得访问权，并通过协调器读写。
enum Files {
    /// 网盘文件可能要先下载，放到后台线程
    static func read(_ url: URL) async throws -> (data: Data, bookmark: Data?) {
        try await Task.detached {
            try access(url) {
                let data = try coordinate(reading: url)
                return (data, try? url.bookmarkData())
            }
        }.value
    }

    /// 写完再读回来核对，不一致就报错
    static func write(_ data: Data, to url: URL) async throws {
        try await Task.detached {
            try access(url) {
                var failure: NSError?, result: Result<Void, Error> = .success(())
                NSFileCoordinator().coordinate(writingItemAt: url, options: [], error: &failure) { target in
                    result = Result { try data.write(to: target) }
                }
                if let failure { throw failure }
                try result.get()
                guard try coordinate(reading: url) == data else { throw CocoaError(.fileWriteUnknown) }
            }
        }.value
    }

    static func resolve(_ bookmark: Data) -> URL? {
        var stale = false
        return try? URL(resolvingBookmarkData: bookmark, bookmarkDataIsStale: &stale)
    }

    private static func access<T>(_ url: URL, _ body: () throws -> T) throws -> T {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return try body()
    }

    private static func coordinate(reading url: URL) throws -> Data {
        var failure: NSError?, result: Result<Data, Error> = .failure(CocoaError(.fileReadUnknown))
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &failure) { source in
            result = Result { try Data(contentsOf: source) }
        }
        if let failure { throw failure }
        return try result.get()
    }

    /// 放进临时文件夹，供“存储到文件”和共享使用
    static func temporary(_ data: Data, name: String) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(name)
        try data.write(to: url)
        return url
    }
}

@MainActor enum Dialogs {
    static var top: UIViewController? {
        let window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
        var controller = window?.rootViewController
        while let next = controller?.presentedViewController, !next.isBeingDismissed { controller = next }
        return controller
    }

    @discardableResult static func ask(_ title: String, _ detail: String = "", _ buttons: [String] = ["好"]) async -> Int {
        guard let top else { return buttons.count - 1 }
        return await withCheckedContinuation { done in
            let alert = UIAlertController(title: title, message: detail.isEmpty ? nil : detail, preferredStyle: .alert)
            for (i, name) in buttons.enumerated() {
                let style: UIAlertAction.Style = name == "取消" ? .cancel : (["不保存", "覆盖"].contains(name) ? .destructive : .default)
                alert.addAction(UIAlertAction(title: name, style: style) { _ in done.resume(returning: i) })
            }
            top.present(alert, animated: true)
        }
    }

    static func number(_ title: String, _ value: Int) async -> Int? {
        guard let top else { return nil }
        return await withCheckedContinuation { done in
            let alert = UIAlertController(title: title, message: "行号", preferredStyle: .alert)
            alert.addTextField { $0.text = String(value); $0.keyboardType = .numberPad }
            alert.addAction(UIAlertAction(title: "取消", style: .cancel) { _ in done.resume(returning: nil) })
            alert.addAction(UIAlertAction(title: "转到", style: .default) { [weak alert] _ in
                done.resume(returning: Int(alert?.textFields?.first?.text ?? "") ?? 0)
            })
            top.present(alert, animated: true)
        }
    }

    static func pickFiles() async -> [URL] {
        await PickerDelegate.run(UIDocumentPickerViewController(forOpeningContentTypes: [.text, .data], asCopy: false), multiple: true)
    }

    /// 选位置并存一份，返回新文件的地址
    static func export(_ file: URL) async -> URL? {
        await PickerDelegate.run(UIDocumentPickerViewController(forExporting: [file], asCopy: true), multiple: false).first
    }

    static func share(_ file: URL) {
        guard let top else { return }
        let sheet = UIActivityViewController(activityItems: [file], applicationActivities: nil)
        sheet.popoverPresentationController?.sourceView = top.view
        sheet.popoverPresentationController?.sourceRect = CGRect(x: 40, y: 80, width: 1, height: 1)
        top.present(sheet, animated: true)
    }
}

private final class PickerDelegate: NSObject, UIDocumentPickerDelegate, UIAdaptivePresentationControllerDelegate {
    private var done: CheckedContinuation<[URL], Never>?
    private static var active: PickerDelegate?

    @MainActor static func run(_ picker: UIDocumentPickerViewController, multiple: Bool) async -> [URL] {
        guard let top = Dialogs.top else { return [] }
        return await withCheckedContinuation { done in
            let delegate = PickerDelegate()
            delegate.done = done
            active = delegate
            picker.delegate = delegate
            picker.allowsMultipleSelection = multiple
            picker.shouldShowFileExtensions = true
            top.present(picker, animated: true)
            picker.presentationController?.delegate = delegate
        }
    }

    private func finish(_ urls: [URL]) {
        done?.resume(returning: urls)
        done = nil
        Self.active = nil
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { finish(urls) }
    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { finish([]) }
    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) { finish([]) }
}
