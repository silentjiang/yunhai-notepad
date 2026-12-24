import AppKit
import SwiftUI

@MainActor final class NoteWindow: NSWindow {
    let model: WindowModel

    init(model: WindowModel) {
        self.model = model
        super.init(contentRect: NSRect(x: 0, y: 0, width: 900, height: 620),
                   styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                   backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        titlebarAppearsTransparent = true
        titleVisibility = .hidden
        tabbingMode = .disallowed
        model.window = self
        contentView = NSHostingView(rootView: NotepadView(model: model))
    }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuItemValidation {
    static let shared = AppDelegate()

    private(set) var windows: [NoteWindow] = []
    private var settings: NSWindow?
    private var sessionTimer: Timer?
    /// 最后一个窗口关掉后，会话已存好，不要再用空内容覆盖
    private var sessionClosed = false

    // MARK: 启动与退出

    func applicationWillFinishLaunching(_ notification: Notification) {
        buildMenu()
        Prefs.shared.applyTheme()
        let docs = Prefs.shared.restoreSession ? Session.load() : []
        newWindow(docs)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.activate()
        DefaultApp.shared.setUpOnFirstRun()
    }

    func application(_ application: NSApplication, open urls: [URL]) { open(urls, in: nil) }

    func applicationDidBecomeActive(_ notification: Notification) {
        windows.forEach { $0.model.reloadChangedFiles() }
        DefaultApp.shared.refresh()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if windows.isEmpty { newWindow() }
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if !Prefs.shared.restoreSession {
            for window in windows {
                for doc in window.model.docs where !window.model.confirmClose(doc) { return .terminateCancel }
            }
        }
        saveSession()
        return .terminateNow
    }

    // MARK: 窗口

    @discardableResult func newWindow(_ docs: [Doc] = []) -> NoteWindow {
        let window = NoteWindow(model: WindowModel(docs: docs))
        window.delegate = self
        if let last = windows.last {
            window.setFrameTopLeftPoint(NSPoint(x: last.frame.minX + 28, y: last.frame.maxY - 28))
        } else {
            window.center()
            window.setFrameAutosaveName("main")
        }
        windows.append(window)
        sessionClosed = false
        window.makeKeyAndOrderFront(nil)
        window.model.applyPrefs()
        window.model.focusEditor()
        return window
    }

    var front: NoteWindow? { (NSApp.keyWindow as? NoteWindow) ?? (NSApp.mainWindow as? NoteWindow) ?? windows.last }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard let window = sender as? NoteWindow else { return true }
        if windows.count == 1, Prefs.shared.restoreSession { return true }
        for doc in window.model.docs where !window.model.confirmClose(doc) { return false }
        return true
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NoteWindow else { return }
        if windows.count == 1 {
            if Prefs.shared.restoreSession { saveSession() } else { Session.save([]) }
            sessionClosed = true
        }
        windows.removeAll { $0 === window }
        if !windows.isEmpty { scheduleSession() }
    }

    // MARK: 打开文件

    func open(_ urls: [URL], in target: NSWindow?) {
        for url in urls.map({ $0.standardizedFileURL }) {
            if let window = windows.first(where: { $0.model.docs.contains { $0.url == url } }),
               let doc = window.model.docs.first(where: { $0.url == url }) {
                window.model.select(doc)
                window.makeKeyAndOrderFront(nil)
                continue
            }
            guard let doc = WindowModel.read(url) else { continue }
            Prefs.shared.noteRecent(url)
            let window = (target as? NoteWindow) ?? front
            if let window, !Prefs.shared.openInNewWindow || window.model.current.isPristine {
                window.model.add(doc)
                window.makeKeyAndOrderFront(nil)
            } else {
                newWindow([doc])
            }
        }
    }

    // MARK: 会话

    func scheduleSession() {
        sessionTimer?.invalidate()
        sessionTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { _ in
            MainActor.assumeIsolated { AppDelegate.shared.saveSession() }
        }
    }

    func saveSession() {
        sessionTimer?.invalidate()
        guard !sessionClosed, !windows.isEmpty else { return }
        Session.save(windows.flatMap { $0.model.docs })
    }

    // MARK: 设置

    @objc func showSettings(_ sender: Any?) {
        if settings == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView()))
            window.title = "设置"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            settings = window
        }
        settings?.makeKeyAndOrderFront(nil)
    }

    func changeFont() {
        front?.makeKeyAndOrderFront(nil)
        front?.model.perform(.font)
    }

    // MARK: 菜单栏

    private func buildMenu() {
        let main = NSMenu()
        let app = NSMenu()
        app.addItem(withTitle: "关于云海记事本", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: "设置…", action: #selector(showSettings(_:)), keyEquivalent: ",").target = self
        app.addItem(.separator())
        app.addItem(withTitle: "隐藏云海记事本", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let others = app.addItem(withTitle: "隐藏其他", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        others.keyEquivalentModifierMask = [.command, .option]
        app.addItem(withTitle: "全部显示", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(item(.quit))
        add(app, "云海记事本", to: main)
        add(menu(Command.file.filter { $0 != .quit }), "文件", to: main)
        add(menu(Command.edit), "编辑", to: main)
        add(menu(Command.view), "查看", to: main)
        let window = NSMenu()
        window.addItem(withTitle: "最小化", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        window.addItem(withTitle: "缩放", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        add(window, "窗口", to: main)
        NSApp.mainMenu = main
        NSApp.windowsMenu = window
    }

    private func add(_ menu: NSMenu, _ title: String, to main: NSMenu) {
        menu.title = title
        let holder = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        holder.submenu = menu
        main.addItem(holder)
    }

    private func menu(_ commands: [Command?]) -> NSMenu {
        let menu = NSMenu()
        for command in commands { menu.addItem(command.map(item) ?? .separator()) }
        return menu
    }

    private func item(_ command: Command) -> NSMenuItem {
        let item = NSMenuItem(title: command.title, action: command.standardAction ?? #selector(run(_:)),
                              keyEquivalent: command.key?.0 ?? "")
        item.keyEquivalentModifierMask = command.key?.1 ?? []
        if command.standardAction == nil { item.target = self }
        item.representedObject = command.rawValue
        return item
    }

    @objc private func run(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let command = Command(rawValue: raw) else { return }
        // 设置窗口在最前时，⌘W 关的是设置窗口
        if command == .closeTab, let key = NSApp.keyWindow, !(key is NoteWindow) { key.performClose(nil); return }
        (front ?? newWindow()).model.perform(command)
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        guard let raw = item.representedObject as? String, let command = Command(rawValue: raw) else { return true }
        guard let model = front?.model else { return [.newTab, .newWindow, .open].contains(command) }
        item.state = model.isOn(command) == true ? .on : .off
        return model.isEnabled(command)
    }
}
