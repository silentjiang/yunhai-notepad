import Observation
import SwiftUI

enum Theme: String, CaseIterable {
    case system, light, dark
    var title: String {
        switch self {
        case .system: "使用系统设置"
        case .light: "浅色"
        case .dark: "深色"
        }
    }
    var scheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

@MainActor @Observable final class Prefs {
    static let shared = Prefs()
    static let fonts = [("", "系统字体"), ("Menlo-Regular", "Menlo（等宽）"), ("CourierNewPSMT", "Courier New"), ("Georgia", "Georgia")]
    @ObservationIgnored private let store = UserDefaults.standard

    var theme: Theme { didSet { store.set(theme.rawValue, forKey: "theme") } }
    var fontName: String { didSet { store.set(fontName, forKey: "fontName") } }
    var fontSize: Double { didSet { store.set(fontSize, forKey: "fontSize") } }
    var wordWrap: Bool { didSet { store.set(wordWrap, forKey: "wordWrap") } }
    var statusBar: Bool { didSet { store.set(statusBar, forKey: "statusBar") } }
    var spellCheck: Bool { didSet { store.set(spellCheck, forKey: "spellCheck") } }
    var autocorrect: Bool { didSet { store.set(autocorrect, forKey: "autocorrect") } }
    var header: String { didSet { store.set(header, forKey: "header") } }
    var footer: String { didSet { store.set(footer, forKey: "footer") } }

    private init() {
        store.register(defaults: ["fontName": "Menlo-Regular", "fontSize": 16.0, "wordWrap": true, "statusBar": true,
                                  "spellCheck": false, "autocorrect": false, "header": "&f", "footer": "第 &p 页"])
        theme = Theme(rawValue: store.string(forKey: "theme") ?? "") ?? .system
        fontName = store.string(forKey: "fontName")!
        fontSize = store.double(forKey: "fontSize")
        wordWrap = store.bool(forKey: "wordWrap")
        statusBar = store.bool(forKey: "statusBar")
        spellCheck = store.bool(forKey: "spellCheck")
        autocorrect = store.bool(forKey: "autocorrect")
        header = store.string(forKey: "header")!
        footer = store.string(forKey: "footer")!
    }

    func font(zoom: Int = 100) -> UIFont {
        let size = fontSize * Double(zoom) / 100
        return UIFont(name: fontName, size: size) ?? .systemFont(ofSize: size)
    }
}
