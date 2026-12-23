import AppKit
import Observation

enum Theme: String, CaseIterable {
    case system, light, dark
    var title: String { ["system": "使用系统设置", "light": "浅色", "dark": "深色"][rawValue]! }
}

@MainActor @Observable final class Prefs {
    static let shared = Prefs()
    @ObservationIgnored private let store = UserDefaults.standard

    var theme: Theme { didSet { store.set(theme.rawValue, forKey: "theme"); changed() } }
    var fontName: String { didSet { store.set(fontName, forKey: "fontName"); changed() } }
    var fontSize: Double { didSet { store.set(fontSize, forKey: "fontSize"); changed() } }
    var wordWrap: Bool { didSet { store.set(wordWrap, forKey: "wordWrap"); changed() } }
    var statusBar: Bool { didSet { store.set(statusBar, forKey: "statusBar") } }
    var spellCheck: Bool { didSet { store.set(spellCheck, forKey: "spellCheck"); changed() } }
    var autocorrect: Bool { didSet { store.set(autocorrect, forKey: "autocorrect"); changed() } }
    var openInNewWindow: Bool { didSet { store.set(openInNewWindow, forKey: "openInNewWindow") } }
    var restoreSession: Bool { didSet { store.set(restoreSession, forKey: "restoreSession") } }
    var keepRecents: Bool {
        didSet { store.set(keepRecents, forKey: "keepRecents"); if !keepRecents { recents = [] } }
    }
    var recents: [String] { didSet { store.set(recents, forKey: "recents") } }
    var header: String { didSet { store.set(header, forKey: "header") } }
    var footer: String { didSet { store.set(footer, forKey: "footer") } }

    private init() {
        store.register(defaults: [
            "fontName": "Menlo-Regular", "fontSize": 13.0, "wordWrap": true, "statusBar": true,
            "spellCheck": false, "autocorrect": false, "openInNewWindow": false, "restoreSession": true,
            "keepRecents": true, "header": "&f", "footer": "第 &p 页", "NSQuitAlwaysKeepsWindows": false,
        ])
        theme = Theme(rawValue: store.string(forKey: "theme") ?? "") ?? .system
        fontName = store.string(forKey: "fontName")!
        fontSize = store.double(forKey: "fontSize")
        wordWrap = store.bool(forKey: "wordWrap")
        statusBar = store.bool(forKey: "statusBar")
        spellCheck = store.bool(forKey: "spellCheck")
        autocorrect = store.bool(forKey: "autocorrect")
        openInNewWindow = store.bool(forKey: "openInNewWindow")
        restoreSession = store.bool(forKey: "restoreSession")
        keepRecents = store.bool(forKey: "keepRecents")
        recents = store.stringArray(forKey: "recents") ?? []
        header = store.string(forKey: "header")!
        footer = store.string(forKey: "footer")!
    }

    var font: NSFont { NSFont(name: fontName, size: fontSize) ?? .monospacedSystemFont(ofSize: fontSize, weight: .regular) }

    func noteRecent(_ url: URL) {
        guard keepRecents else { return }
        recents = Array(([url.path] + recents.filter { $0 != url.path }).prefix(10))
    }

    func applyTheme() {
        switch theme {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }

    private func changed() {
        applyTheme()
        AppDelegate.shared.windows.forEach { $0.model.applyPrefs() }
    }
}
