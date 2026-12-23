import AppKit

enum Command: String {
    case newTab, newWindow, open, save, saveAs, saveAll, pageSetup, print, closeTab, closeWindow, quit
    case undo, redo, cut, copy, paste, delete, bing, find, findNext, findPrevious, replace, goTo, selectAll, timeDate, font
    case zoomIn, zoomOut, zoomReset, statusBar, wordWrap

    static let file: [Command?] = [.newTab, .newWindow, .open, .save, .saveAs, .saveAll, nil,
                                   .pageSetup, .print, nil, .closeTab, .closeWindow, .quit]
    static let edit: [Command?] = [.undo, .redo, nil, .cut, .copy, .paste, .delete, nil, .bing, nil,
                                   .find, .findNext, .findPrevious, .replace, .goTo, nil, .selectAll, .timeDate, nil, .font]
    static let view: [Command?] = [.zoomIn, .zoomOut, .zoomReset, nil, .statusBar, .wordWrap]

    var title: String {
        switch self {
        case .newTab: "新建标签页"
        case .newWindow: "新建窗口"
        case .open: "打开…"
        case .save: "保存"
        case .saveAs: "另存为…"
        case .saveAll: "全部保存"
        case .pageSetup: "页面设置…"
        case .print: "打印…"
        case .closeTab: "关闭标签页"
        case .closeWindow: "关闭窗口"
        case .quit: "退出"
        case .undo: "撤销"
        case .redo: "重做"
        case .cut: "剪切"
        case .copy: "复制"
        case .paste: "粘贴"
        case .delete: "删除"
        case .bing: "使用必应搜索"
        case .find: "查找…"
        case .findNext: "查找下一个"
        case .findPrevious: "查找上一个"
        case .replace: "替换…"
        case .goTo: "转到…"
        case .selectAll: "全选"
        case .timeDate: "时间/日期"
        case .font: "字体…"
        case .zoomIn: "放大"
        case .zoomOut: "缩小"
        case .zoomReset: "还原默认缩放"
        case .statusBar: "状态栏"
        case .wordWrap: "自动换行"
        }
    }

    var key: (String, NSEvent.ModifierFlags)? {
        switch self {
        case .newTab: ("n", .command)
        case .newWindow: ("n", [.command, .shift])
        case .open: ("o", .command)
        case .save: ("s", .command)
        case .saveAs: ("s", [.command, .shift])
        case .saveAll: ("s", [.command, .option])
        case .print: ("p", .command)
        case .closeTab: ("w", .command)
        case .closeWindow: ("w", [.command, .shift])
        case .quit: ("q", .command)
        case .undo: ("z", .command)
        case .redo: ("z", [.command, .shift])
        case .cut: ("x", .command)
        case .copy: ("c", .command)
        case .paste: ("v", .command)
        case .bing: ("e", .command)
        case .find: ("f", .command)
        case .findNext: ("g", .command)
        case .findPrevious: ("g", [.command, .shift])
        case .replace: ("f", [.command, .option])
        case .goTo: ("l", .command)
        case .selectAll: ("a", .command)
        case .timeDate: (String(UnicodeScalar(NSF5FunctionKey)!), [])
        case .zoomIn: ("+", .command)
        case .zoomOut: ("-", .command)
        case .zoomReset: ("0", .command)
        case .pageSetup, .delete, .font, .statusBar, .wordWrap: nil
        }
    }

    /// 这些走系统的响应链，查找框、保存面板里也能用
    var standardAction: Selector? {
        switch self {
        case .undo: Selector(("undo:"))
        case .redo: Selector(("redo:"))
        case .cut: #selector(NSText.cut(_:))
        case .copy: #selector(NSText.copy(_:))
        case .paste: #selector(NSText.paste(_:))
        case .delete: #selector(NSText.delete(_:))
        case .selectAll: #selector(NSText.selectAll(_:))
        case .quit: #selector(NSApplication.terminate(_:))
        default: nil
        }
    }
}
