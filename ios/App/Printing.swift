import UIKit

@MainActor enum Printing {
    static func run(_ doc: Doc) {
        let formatter = UISimpleTextPrintFormatter(text: doc.text)
        formatter.font = Prefs.shared.font().withSize(11)
        formatter.color = .black
        formatter.perPageContentInsets = UIEdgeInsets(top: 0, left: 54, bottom: 0, right: 54)
        let renderer = PageRenderer(file: doc.title, header: Prefs.shared.header, footer: Prefs.shared.footer)
        renderer.headerHeight = 54
        renderer.footerHeight = 54
        renderer.addPrintFormatter(formatter, startingAtPageAt: 0)
        let info = UIPrintInfo.printInfo()
        info.outputType = .grayscale
        info.jobName = doc.title
        let controller = UIPrintInteractionController.shared
        controller.printInfo = info
        controller.printPageRenderer = renderer
        controller.present(animated: true)
    }
}

private final class PageRenderer: UIPrintPageRenderer {
    let file: String, header: String, footer: String

    init(file: String, header: String, footer: String) {
        self.file = file
        self.header = header
        self.footer = footer
    }

    override func drawHeaderForPage(at index: Int, in rect: CGRect) { draw(header, index, rect) }
    override func drawFooterForPage(at index: Int, in rect: CGRect) { draw(footer, index, rect) }

    private func draw(_ pattern: String, _ index: Int, _ rect: CGRect) {
        let parts = TextTools.headerFooter(pattern, file: file, page: index + 1)
        let area = rect.insetBy(dx: 54, dy: 20)
        for (text, alignment) in [(parts.left, NSTextAlignment.left), (parts.center, .center), (parts.right, .right)] {
            let style = NSMutableParagraphStyle()
            style.alignment = alignment
            (text as NSString).draw(in: area, withAttributes: [.font: UIFont.systemFont(ofSize: 10),
                                                               .foregroundColor: UIColor.black, .paragraphStyle: style])
        }
    }
}
