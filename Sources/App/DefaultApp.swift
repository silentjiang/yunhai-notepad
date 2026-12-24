import AppKit
import Observation
import UniformTypeIdentifiers

/// 把云海记事本设为 txt（public.plain-text）的默认打开软件。
/// 只在第一次运行时自动设一次；以后用户改成别的软件，不会再改回来。
@MainActor @Observable final class DefaultApp {
    static let shared = DefaultApp()

    /// App 在临时位置运行，要先移到「应用程序」才能设置；窗口顶部会显示提示
    var needsMove = false
    private(set) var isDefault = false
    private(set) var busy = false

    @ObservationIgnored private let store = UserDefaults.standard
    @ObservationIgnored private let handledKey = "defaultAppHandled"
    @ObservationIgnored private let previousKey = "previousDefaultApp"

    private init() { refresh() }

    private var current: URL? { NSWorkspace.shared.urlForApplication(toOpen: .plainText) }

    /// 从「下载」等位置直接运行时，系统可能把 App 放在临时的只读位置，这个位置不能用来登记
    private var isTranslocated: Bool { Bundle.main.bundlePath.contains("/AppTranslocation/") }

    /// 原来的默认软件；没有记录或已经被删除时，用系统自带的「文本编辑」
    private var previous: URL? {
        if let path = store.string(forKey: previousKey), FileManager.default.fileExists(atPath: path) {
            return URL(fileURLWithPath: path)
        }
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.TextEdit")
    }

    var previousName: String {
        guard let previous else { return "原来的软件" }
        let name = FileManager.default.displayName(atPath: previous.path)
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }

    func refresh() { isDefault = isSelf(current) }

    private func isSelf(_ url: URL?) -> Bool {
        guard let id = Bundle.main.bundleIdentifier, let url else { return false }
        return Bundle(url: url)?.bundleIdentifier == id
    }

    /// 第一次运行时调用
    func setUpOnFirstRun() {
        guard Bundle.main.bundleIdentifier != nil, !store.bool(forKey: handledKey) else { return }
        refresh()
        if isDefault { store.set(true, forKey: handledKey); return }
        makeDefault()
    }

    func makeDefault() {
        // 位置不对时不算处理过，移到「应用程序」后再打开会重新设置
        if isTranslocated { needsMove = true; return }
        guard !busy else { return }
        store.set(true, forKey: handledKey)
        if let current, !isSelf(current) { store.set(current.path, forKey: previousKey) }
        change(to: Bundle.main.bundleURL)
    }

    func restorePrevious() {
        guard let previous else { return }
        change(to: previous)
    }

    /// 较新的 macOS 会先弹出系统确认，用户选择后才返回；结果以系统里的实际设置为准
    private func change(to app: URL) {
        guard !busy else { return }
        busy = true
        Task {
            do {
                try await NSWorkspace.shared.setDefaultApplication(at: app, toOpen: .plainText)
            } catch {
                NSLog("设置默认打开软件没有完成：%@", error.localizedDescription)
            }
            busy = false
            refresh()
        }
    }
}
