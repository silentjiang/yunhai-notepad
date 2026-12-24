import NotepadCore
import SwiftUI

struct NotepadView: View {
    @Bindable var model: WindowModel
    private let prefs = Prefs.shared

    var body: some View {
        VStack(spacing: 0) {
            TabStrip(model: model)
            MenuRow(model: model)
            Divider()
            if DefaultApp.shared.needsMove { MoveNotice() }
            EditorHost(doc: model.current)
                .overlay(alignment: .top) { if model.showFind { FindBar(model: model).padding(8) } }
            if prefs.statusBar {
                Divider()
                StatusBar(model: model)
            }
        }
        .ignoresSafeArea()
        .frame(minWidth: 460, minHeight: 260)
        .onChange(of: "\(model.current.title)|\(model.current.isDirty)", initial: true) {
            model.window?.title = model.current.title + " - 云海记事本"
            model.window?.isDocumentEdited = model.current.isDirty
        }
    }
}

/// 提示先把 App 移到「应用程序」
private struct MoveNotice: View {
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text("请先退出，把云海记事本移到「应用程序」文件夹再打开，才能设为 txt 的默认打开软件。")
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button { DefaultApp.shared.needsMove = false } label: {
                    Image(systemName: "xmark").frame(width: 20, height: 20).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help("关闭提示")
            }
            .font(.system(size: 12))
            .padding(.horizontal, 14).padding(.vertical, 6)
            .background(Color.accentColor.opacity(0.12))
            Divider()
        }
    }
}

private struct TabStrip: View {
    let model: WindowModel

    var body: some View {
        HStack(spacing: 2) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 2) { ForEach(model.docs) { TabItem(model: model, doc: $0).id($0.id) } }
                }
                .onChange(of: model.current.id) { proxy.scrollTo(model.current.id) }
            }
            .fixedSize(horizontal: model.docs.count < 4, vertical: false)
            Button { model.perform(.newTab) } label: {
                Image(systemName: "plus").frame(width: 28, height: 28).contentShape(Rectangle())
            }
            .buttonStyle(.plain).help("新建标签页")
            Spacer(minLength: 0)
        }
        .padding(.leading, 80).padding(.trailing, 8).padding(.top, 6)
        .frame(height: 40)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

private struct TabItem: View {
    let model: WindowModel
    let doc: Doc
    @State private var hovering = false

    var body: some View {
        let active = model.current === doc
        HStack(spacing: 6) {
            Text(doc.title).lineLimit(1).truncationMode(.middle).font(.system(size: 12))
            Spacer(minLength: 0)
            Button { model.close(doc) } label: {
                Image(systemName: doc.isDirty && !hovering ? "circle.fill" : "xmark")
                    .font(.system(size: doc.isDirty && !hovering ? 7 : 9))
                    .frame(width: 18, height: 18).contentShape(Rectangle())
            }
            .buttonStyle(.plain).help("关闭标签页")
        }
        .padding(.leading, 12).padding(.trailing, 6)
        .frame(width: 170, height: 34)
        .background(active ? Color(nsColor: .textBackgroundColor) : (hovering ? Color.primary.opacity(0.06) : .clear),
                    in: UnevenRoundedRectangle(topLeadingRadius: 8, topTrailingRadius: 8))
        .contentShape(Rectangle())
        .onTapGesture { model.select(doc) }
        .onHover { hovering = $0 }
        .help(doc.url?.path ?? doc.title)
    }
}

private struct MenuRow: View {
    let model: WindowModel

    var body: some View {
        HStack(spacing: 4) {
            menu("文件") {
                items(Array(Command.file.prefix(3)))
                if !Prefs.shared.recents.isEmpty {
                    Menu("最近使用的文件") {
                        ForEach(Prefs.shared.recents, id: \.self) { path in
                            Button((path as NSString).lastPathComponent) {
                                AppDelegate.shared.open([URL(fileURLWithPath: path)], in: model.window)
                            }
                        }
                        Divider()
                        Button("清除列表") { Prefs.shared.recents = [] }
                    }
                }
                items(Array(Command.file.dropFirst(3)))
            }
            menu("编辑") { items(Command.edit) }
            menu("查看") { items(Command.view) }
            Spacer()
            Button { AppDelegate.shared.showSettings(nil) } label: {
                Image(systemName: "gearshape").frame(width: 28, height: 24).contentShape(Rectangle())
            }
            .buttonStyle(.plain).help("设置")
        }
        .padding(.horizontal, 8)
        .frame(height: 34)
        .background(Color(nsColor: .textBackgroundColor))
    }

    private func menu(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        Menu(title, content: content)
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .padding(.horizontal, 8)
    }

    private func items(_ commands: [Command?]) -> some View {
        ForEach(Array(commands.enumerated()), id: \.offset) { _, command in
            if let command {
                if let on = model.isOn(command) {
                    Toggle(command.title, isOn: Binding(get: { on }, set: { _ in model.perform(command) }))
                } else {
                    Button(command.title) { model.perform(command) }.disabled(!model.isEnabled(command))
                }
            } else {
                Divider()
            }
        }
    }
}

private struct FindBar: View {
    @Bindable var model: WindowModel
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Button { model.showReplace.toggle() } label: {
                    Image(systemName: model.showReplace ? "chevron.up" : "chevron.down").frame(width: 18)
                }
                .buttonStyle(.plain).help("显示或隐藏替换")
                TextField("查找", text: $model.query)
                    .textFieldStyle(.roundedBorder).focused($focused)
                    .onSubmit { model.find(backwards: false); focused = true }
                Button { model.find(backwards: false) } label: { Image(systemName: "arrow.down") }.help("查找下一个")
                Button { model.find(backwards: true) } label: { Image(systemName: "arrow.up") }.help("查找上一个")
                Menu {
                    Toggle("区分大小写", isOn: $model.matchCase)
                    Toggle("循环查找", isOn: $model.wrapAround)
                } label: { Image(systemName: "slider.horizontal.3") }
                .menuIndicator(.hidden).fixedSize().help("查找选项")
                Button { close() } label: { Image(systemName: "xmark") }
                    .buttonStyle(.plain).keyboardShortcut(.cancelAction).help("关闭")
            }
            if model.showReplace {
                HStack(spacing: 6) {
                    Color.clear.frame(width: 18, height: 1)
                    TextField("替换", text: $model.replacement).textFieldStyle(.roundedBorder)
                    Button("替换") { model.replaceOne() }
                    Button("全部替换") { model.replaceAll() }
                }
                .disabled(model.query.isEmpty)
            }
            if !model.findMessage.isEmpty {
                Text(model.findMessage).font(.system(size: 11)).foregroundStyle(.secondary).padding(.leading, 24)
            }
        }
        .padding(10)
        .frame(maxWidth: 480)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(.separator))
        .shadow(radius: 4, y: 2)
        .onChange(of: model.findFocus, initial: true) { DispatchQueue.main.async { focused = true } }
    }

    private func close() {
        model.showFind = false
        model.focusEditor()
    }
}

private struct StatusBar: View {
    let model: WindowModel

    var body: some View {
        let doc = model.current, stats = doc.stats
        HStack(spacing: 0) {
            Text("行 \(stats.line)，列 \(stats.column)").frame(minWidth: 110, alignment: .leading)
            separator
            Text(stats.selected > 0 ? "已选 \(stats.selected) / 共 \(stats.characters) 个字符" : "\(stats.characters) 个字符")
            Spacer()
            Text("\(model.zoom)%")
            separator
            Menu(doc.format.lineEnding.title) {
                ForEach(LineEnding.allCases, id: \.self) { ending in
                    Button("改为 " + ending.title) { doc.setLineEnding(ending) }
                }
            }
            separator
            Menu(doc.format.encoding.title) {
                Section("保存时使用") {
                    ForEach(FileEncoding.choices, id: \.self) { encoding in
                        Button(encoding.title) { doc.setEncoding(encoding) }
                    }
                }
                if doc.url != nil {
                    Menu("显示乱码？换编码重新打开") {
                        ForEach([FileEncoding.ansi(936), .ansi(950), .ansi(932), .ansi(949), .ansi(1252), .utf8], id: \.self) { encoding in
                            Button(encoding.title) { model.reopen(encoding) }
                        }
                    }
                }
            }
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden)
        .fixedSize(horizontal: false, vertical: true)
        .font(.system(size: 11))
        .lineLimit(1)
        .padding(.horizontal, 14)
        .frame(height: 26)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var separator: some View { Divider().frame(height: 14).padding(.horizontal, 12) }
}

/// 把当前标签自己的文本框放进窗口
private struct EditorHost: NSViewRepresentable {
    let doc: Doc

    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ host: NSView, context: Context) {
        guard doc.scroll.superview !== host else { return }
        host.subviews.forEach { $0.removeFromSuperview() }
        doc.scroll.frame = host.bounds
        doc.scroll.autoresizingMask = [.width, .height]
        host.addSubview(doc.scroll)
    }
}

struct SettingsView: View {
    @Bindable private var prefs = Prefs.shared

    var body: some View {
        Form {
            Picker("应用主题", selection: $prefs.theme) { ForEach(Theme.allCases, id: \.self) { Text($0.title) } }
            LabeledContent("字体") {
                HStack {
                    Text("\(prefs.font.displayName ?? prefs.fontName) \(Int(prefs.fontSize))")
                    Button("更改…") { AppDelegate.shared.changeFont() }
                }
            }
            Toggle("自动换行", isOn: $prefs.wordWrap)
            Picker("打开文件", selection: $prefs.openInNewWindow) {
                Text("在新标签页中打开").tag(false)
                Text("在新窗口中打开").tag(true)
            }
            Picker("启动时", selection: $prefs.restoreSession) {
                Text("继续上次的内容（含未保存的）").tag(true)
                Text("打开空白窗口").tag(false)
            }
            LabeledContent("txt 的默认打开软件") {
                if DefaultApp.shared.isDefault {
                    HStack {
                        Text("云海记事本")
                        Button("恢复为「\(DefaultApp.shared.previousName)」") { DefaultApp.shared.restorePrevious() }
                    }
                } else {
                    Button("设为云海记事本") { DefaultApp.shared.makeDefault() }
                }
            }
            .disabled(DefaultApp.shared.busy)
            Toggle("记住最近使用的文件", isOn: $prefs.keepRecents)
            Toggle("拼写检查", isOn: $prefs.spellCheck)
            Toggle("自动更正（会自动改动输入的单词）", isOn: $prefs.autocorrect)
            Section {
                TextField("打印页眉", text: $prefs.header)
                TextField("打印页脚", text: $prefs.footer)
            } footer: {
                Text("&f 文件名，&p 页码，&d 日期，&t 时间，&l &c &r 左中右对齐").font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Text("云海记事本 \(version)")
                Text(Self.disclaimer).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("开源许可证与声明") { openLicenses() }
            }
        }
        .formStyle(.grouped)
        .frame(width: 460, height: 520)
    }

    private var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }

    /// 在访达中打开 App 里的 licenses 文件夹
    private func openLicenses() {
        guard let url = Bundle.main.resourceURL?.appendingPathComponent("licenses", isDirectory: true),
              FileManager.default.fileExists(atPath: url.path) else { return }
        NSWorkspace.shared.open(url)
    }

    /// 与 licenses/免责声明.txt 的中文部分一致
    private static let disclaimer = """
        本软件为免费的开源工具，供个人学习与研究使用。

        本软件是独立开发的，与微软公司（Microsoft）没有任何关联，也未获得其授权或认可。Windows、记事本（Notepad）等名称和商标归其各自权利人所有，文中提及仅为说明用途和兼容性。

        使用者应自行备份重要文件，并在保存后核对内容。因使用本软件造成的文件损坏、内容丢失或格式变化，由使用者自行承担。

        本软件按「现状」提供，不作任何明示或默示的保证。在适用法律允许的最大范围内，开发者不对使用本软件产生的任何直接或间接后果承担责任。使用本软件即表示你已阅读并同意本声明。
        """
}
