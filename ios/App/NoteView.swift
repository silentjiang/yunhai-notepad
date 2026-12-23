import SwiftUI

struct NoteView: View {
    @Bindable var model: NoteModel
    private let prefs = Prefs.shared

    var body: some View {
        VStack(spacing: 0) {
            TabStrip(model: model)
            MenuRow(model: model)
            Divider()
            if model.showFind { FindBar(model: model); Divider() }
            EditorHost(doc: model.current)
            if prefs.statusBar {
                Divider()
                StatusBar(model: model)
            }
        }
        .background(Color(.systemBackground))
        .overlay { if model.busy { ProgressView().controlSize(.large) } }
        .sheet(isPresented: $model.showSettings) { SettingsView() }
        .onChange(of: [prefs.fontName, "\(prefs.fontSize)", "\(prefs.wordWrap)", "\(prefs.spellCheck)", "\(prefs.autocorrect)"]) {
            model.applyPrefs()
        }
    }
}

private struct TabStrip: View {
    let model: NoteModel

    var body: some View {
        HStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 2) { ForEach(model.docs) { TabItem(model: model, doc: $0).id($0.id) } }
                        .padding(.leading, 6)
                }
                .onChange(of: model.current.id) { withAnimation { proxy.scrollTo(model.current.id) } }
            }
            Button { model.newTab() } label: { Image(systemName: "plus").frame(width: 44, height: 40) }
                .accessibilityLabel("新建标签页")
        }
        .frame(height: 44)
        .background(Color(.secondarySystemBackground))
    }
}

private struct TabItem: View {
    let model: NoteModel
    let doc: Doc

    var body: some View {
        let active = model.current === doc
        HStack(spacing: 2) {
            Button { model.select(doc) } label: {
                HStack(spacing: 5) {
                    if doc.isDirty { Circle().frame(width: 6, height: 6).accessibilityLabel("未保存") }
                    Text(doc.title).font(.subheadline).lineLimit(1).truncationMode(.middle)
                }
                .frame(maxWidth: 150, minHeight: 38)
                .contentShape(Rectangle())
            }
            Button { Task { await model.close(doc) } } label: {
                Image(systemName: "xmark").font(.system(size: 11, weight: .medium)).frame(width: 30, height: 38)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("关闭 \(doc.title)")
        }
        .buttonStyle(.plain)
        .padding(.leading, 12)
        .background(active ? Color(.systemBackground) : .clear, in: UnevenRoundedRectangle(topLeadingRadius: 8, topTrailingRadius: 8))
    }
}

private struct MenuRow: View {
    let model: NoteModel
    @Bindable private var prefs = Prefs.shared

    var body: some View {
        let doc = model.current, undo = doc.editor.undoManager
        let _ = doc.stats   // 文字或选区变化后刷新菜单的可用状态
        HStack(spacing: 0) {
            menu("文件") {
                button("新建标签页", "plus") { model.newTab() }
                button("打开…", "folder") { Task { await model.openPicker() } }
                Divider()
                button("保存", "square.and.arrow.down") { Task { await model.save(doc) } }
                button("另存为…", "square.and.arrow.down.on.square") { Task { await model.save(doc, as: true) } }
                button("全部保存", "tray.and.arrow.down") { Task { await model.saveAll() } }
                Divider()
                button("共享…", "square.and.arrow.up") { Task { await model.share() } }
                button("打印…", "printer") { Printing.run(doc) }
                Divider()
                button("关闭标签页", "xmark") { Task { await model.close(doc) } }
            }
            menu("编辑") {
                button("撤销", "arrow.uturn.backward") { undo?.undo() }.disabled(undo?.canUndo != true)
                button("重做", "arrow.uturn.forward") { undo?.redo() }.disabled(undo?.canRedo != true)
                Divider()
                button("剪切", "scissors") { doc.editor.cut(nil) }.disabled(doc.stats.selected == 0)
                button("复制", "doc.on.doc") { doc.editor.copy(nil) }.disabled(doc.stats.selected == 0)
                button("粘贴", "doc.on.clipboard") { doc.editor.paste(nil) }
                button("全选", "selection.pin.in.out") { doc.select(NSRange(location: 0, length: doc.stats.characters)) }
                Divider()
                button("查找…", "magnifyingglass") { model.openFind(replace: false) }
                button("替换…", "arrow.left.arrow.right") { model.openFind(replace: true) }
                button("转到…", "arrow.right.to.line") { Task { await model.goToLine() } }
                button("使用必应搜索", "globe") { model.searchWeb() }.disabled(doc.stats.selected == 0)
                Divider()
                button("时间/日期", "clock") { model.insertTimeDate() }
            }
            menu("查看") {
                button("放大", "plus.magnifyingglass") { model.setZoom(model.zoom + 10) }
                button("缩小", "minus.magnifyingglass") { model.setZoom(model.zoom - 10) }
                button("还原默认缩放", "1.magnifyingglass") { model.setZoom(100) }
                Divider()
                Toggle("状态栏", isOn: $prefs.statusBar)
                Toggle("自动换行", isOn: $prefs.wordWrap)
            }
            Spacer()
            if doc.isEditing {
                Button { doc.editor.resignFirstResponder() } label: {
                    Image(systemName: "keyboard.chevron.compact.down").frame(width: 44, height: 40)
                }
                .accessibilityLabel("收起键盘")
            }
            Button { model.showSettings = true } label: { Image(systemName: "gearshape").frame(width: 44, height: 40) }
                .accessibilityLabel("设置")
        }
        .tint(.primary)
        .padding(.horizontal, 4)
        .frame(height: 42)
    }

    private func menu(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        Menu(content: content) { Text(title).padding(.horizontal, 14).frame(height: 40).contentShape(Rectangle()) }
            .menuOrder(.fixed)
    }

    private func button(_ title: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Label(title, systemImage: icon) }
    }
}

private struct FindBar: View {
    @Bindable var model: NoteModel
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                field("查找", $model.query).focused($focused).submitLabel(.search).onSubmit { model.find(backwards: false) }
                icon("chevron.up", "查找上一个") { model.find(backwards: true) }
                icon("chevron.down", "查找下一个") { model.find(backwards: false) }
                Menu {
                    Toggle("区分大小写", isOn: $model.matchCase)
                    Toggle("循环查找", isOn: $model.wrapAround)
                    Toggle("显示替换", isOn: $model.showReplace)
                } label: { Image(systemName: "slider.horizontal.3").frame(width: 36, height: 36) }
                .accessibilityLabel("查找选项")
                icon("xmark", "关闭查找") { model.showFind = false }
            }
            if model.showReplace {
                HStack(spacing: 12) {
                    field("替换为", $model.replacement)
                    Button("替换") { model.replaceOne() }
                    Button("全部") { model.replaceAll() }
                }
                .disabled(model.query.isEmpty)
            }
            if !model.findMessage.isEmpty { Text(model.findMessage).font(.footnote).foregroundStyle(.secondary) }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .onAppear { focused = true }
    }

    private func field(_ title: String, _ text: Binding<String>) -> some View {
        TextField(title, text: text).textFieldStyle(.roundedBorder).autocorrectionDisabled().textInputAutocapitalization(.never)
    }

    private func icon(_ name: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: name).frame(width: 36, height: 36) }.accessibilityLabel(label)
    }
}

private struct StatusBar: View {
    let model: NoteModel

    var body: some View {
        let doc = model.current, stats = doc.stats
        HStack(spacing: 10) {
            Text("行 \(stats.line)，列 \(stats.column)")
            Text(stats.selected > 0 ? "已选 \(stats.selected)" : "\(stats.characters) 字符")
            if model.zoom != 100 { Text("\(model.zoom)%") }
            Spacer(minLength: 0)
            Menu(short(doc.format.lineEnding)) {
                ForEach(LineEnding.allCases, id: \.self) { ending in
                    Button("改为 " + ending.title) { doc.setLineEnding(ending) }
                }
            }
            Menu(short(doc.format.encoding)) {
                Section("保存时使用") {
                    ForEach(FileEncoding.choices, id: \.self) { encoding in
                        Button(encoding.title) { doc.setEncoding(encoding) }
                    }
                }
                if doc.url != nil {
                    Menu("显示乱码？换编码重新打开") {
                        ForEach([FileEncoding.ansi(936), .ansi(950), .ansi(932), .ansi(949), .ansi(1252), .utf8], id: \.self) { encoding in
                            Button(encoding.title) { Task { await model.reopen(encoding) } }
                        }
                    }
                }
            }
        }
        .font(.caption).lineLimit(1).monospacedDigit()
        .tint(.secondary).foregroundStyle(.secondary)
        .padding(.horizontal, 14)
        .frame(height: 32)
        .background(Color(.secondarySystemBackground))
    }

    /// 手机上放不下全称
    private func short(_ ending: LineEnding) -> String { ending.rawValue.uppercased() }
    private func short(_ encoding: FileEncoding) -> String {
        switch encoding {
        case .utf8BOM: "UTF-8 BOM"
        case .ansi(let page): page == 28591 ? "Latin-1" : "ANSI \(page)"
        case .utf16LENoBOM: "UTF-16 LE"
        case .utf16BENoBOM: "UTF-16 BE"
        default: encoding.title
        }
    }
}

struct SettingsView: View {
    @Bindable private var prefs = Prefs.shared
    @Environment(\.dismiss) private var dismiss

    private var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("主题", selection: $prefs.theme) { ForEach(Theme.allCases, id: \.self) { Text($0.title) } }
                    Picker("字体", selection: $prefs.fontName) { ForEach(Prefs.fonts, id: \.0) { Text($0.1).tag($0.0) } }
                    Stepper("字号 \(Int(prefs.fontSize))", value: $prefs.fontSize, in: 8...48)
                    Toggle("自动换行", isOn: $prefs.wordWrap)
                }
                Section {
                    Toggle("拼写检查", isOn: $prefs.spellCheck)
                    Toggle("自动更正", isOn: $prefs.autocorrect)
                } footer: { Text("自动更正会自动改动输入的单词，默认关闭。") }
                Section {
                    LabeledContent("页眉") { TextField("页眉", text: $prefs.header).multilineTextAlignment(.trailing) }
                    LabeledContent("页脚") { TextField("页脚", text: $prefs.footer).multilineTextAlignment(.trailing) }
                } header: { Text("打印") } footer: { Text("&f 文件名，&p 页码，&d 日期，&t 时间，&l &c &r 左中右对齐") }
                Section {
                    LabeledContent("云海记事本", value: version)
                    NavigationLink("免责声明") { document("免责声明", "txt") }
                    NavigationLink("开源许可证（MIT）") { document("LICENSE", nil) }
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }
        .preferredColorScheme(prefs.theme.scheme)
    }

    private func document(_ name: String, _ type: String?) -> some View {
        let text = Bundle.main.url(forResource: name, withExtension: type).flatMap { try? String(contentsOf: $0, encoding: .utf8) }
        return ScrollView {
            Text(text ?? "没有找到文件").font(.footnote).textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading).padding()
        }
        .navigationTitle(name == "LICENSE" ? "开源许可证" : name)
    }
}
