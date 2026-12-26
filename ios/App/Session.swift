import Foundation

/// 隐私优先：标签页和未保存的内容只在内存里，App 被划掉或被系统关掉后就没有了，不写进磁盘。
enum Session {
    /// 启动时清掉旧版本留下的草稿，以及共享、另存为时留下的临时文件
    static func purge() {
        let files = FileManager.default
        let support = files.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? files.removeItem(at: support.appendingPathComponent("session", isDirectory: true))
        // Files.temporary 建的文件夹都以 UUID 命名；其他的可能是系统刚传来要打开的文件，不动
        let temporary = files.temporaryDirectory
        for name in (try? files.contentsOfDirectory(atPath: temporary.path)) ?? [] where UUID(uuidString: name) != nil {
            try? files.removeItem(at: temporary.appendingPathComponent(name))
        }
    }
}
