import Foundation

/// 隐私优先：标签页和未保存的内容只在内存里，退出、崩溃或被强制关闭后就没有了，不写进磁盘。
enum Session {
    /// 启动时清掉旧版本留在“资源库/Application Support/云海记事本”里的草稿
    static func purge() {
        let files = FileManager.default
        let folder = files.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("云海记事本", isDirectory: true)
        try? files.removeItem(at: folder.appendingPathComponent("session", isDirectory: true))
        if (try? files.contentsOfDirectory(atPath: folder.path))?.isEmpty == true { try? files.removeItem(at: folder) }
    }
}
