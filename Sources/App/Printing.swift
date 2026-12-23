import AppKit
import NotepadCore

@MainActor enum Printing {
    static func run(_ doc: Doc, window: NSWindow?) {
        let info = NSPrintInfo.shared.copy() as! NSPrintInfo
        info.dictionary()[NSPrintInfo.AttributeKey.headerAndFooter] = true
        info.isVerticallyCentered = false
        info.horizontalPagination = .fit
        let width = info.paperSize.width - info.leftMargin - info.rightMargin
        let view = PrintTextView(frame: NSRect(x: 0, y: 0, width: width, height: 100))
        view.fileName = doc.title
        view.isRichText = false
        view.appearance = NSAppearance(named: .aqua)
        view.font = Prefs.shared.font
        view.string = doc.text
        view.sizeToFit()
        let operation = NSPrintOperation(view: view, printInfo: info)
        operation.jobTitle = doc.title
        if let window {
            operation.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
        } else {
            operation.run()
        }
    }
}

private final class PrintTextView: NSTextView {
    var fileName = ""

    override var pageHeader: NSAttributedString { line(Prefs.shared.header) }
    override var pageFooter: NSAttributedString { line(Prefs.shared.footer) }

    private func line(_ pattern: String) -> NSAttributedString {
        let operation = NSPrintOperation.current
        let parts = TextTools.headerFooter(pattern, file: fileName, page: operation?.currentPage ?? 1)
        let info = operation?.printInfo ?? .shared
        let width = info.paperSize.width - info.leftMargin - info.rightMargin
        let style = NSMutableParagraphStyle()
        style.tabStops = [NSTextTab(textAlignment: .center, location: width / 2),
                          NSTextTab(textAlignment: .right, location: width)]
        return NSAttributedString(string: "\(parts.left)\t\(parts.center)\t\(parts.right)", attributes: [
            .font: NSFont.systemFont(ofSize: 10), .foregroundColor: NSColor.black, .paragraphStyle: style,
        ])
    }
}
