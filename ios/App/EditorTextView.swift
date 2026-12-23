import SwiftUI
import UIKit

final class EditorTextView: UITextView {
    private var wraps = true
    private var lastHeight: CGFloat = 0

    static func make() -> EditorTextView {
        // TextKit 1：大文件滚动稳定，不换行模式也可靠
        let storage = NSTextStorage(), layout = NSLayoutManager()
        let container = NSTextContainer(size: CGSize(width: 300, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        layout.allowsNonContiguousLayout = true
        storage.addLayoutManager(layout)
        layout.addTextContainer(container)
        let view = EditorTextView(frame: .zero, textContainer: container)
        // 任何“智能”替换都会偷偷改字，全部关掉
        view.smartQuotesType = .no
        view.smartDashesType = .no
        view.smartInsertDeleteType = .no
        view.autocapitalizationType = .none
        view.inlinePredictionType = .no
        view.dataDetectorTypes = []
        view.allowsEditingTextAttributes = false
        view.alwaysBounceVertical = true
        view.keyboardDismissMode = .interactive
        view.textContainerInset = UIEdgeInsets(top: 10, left: 8, bottom: 10, right: 8)
        view.backgroundColor = .systemBackground
        view.textColor = .label
        view.accessibilityIdentifier = "editor"
        return view
    }

    func setWrap(_ on: Bool) {
        guard on != wraps else { return }
        wraps = on
        textContainer.widthTracksTextView = on
        if on {
            textContainer.size.width = max(bounds.width - textContainerInset.left - textContainerInset.right, 50)
            contentOffset.x = 0
        } else {
            textContainer.size.width = 100_000
        }
        layoutManager.textContainerChangedGeometry(textContainer)
        setNeedsLayout()
    }

    override var contentSize: CGSize {
        get { super.contentSize }
        set {
            var size = newValue
            if wraps { size.width = min(size.width, bounds.width) } else {
                let used = layoutManager.usedRect(for: textContainer).width
                size.width = max(bounds.width, used + textContainerInset.left + textContainerInset.right + 10)
            }
            super.contentSize = size
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // 键盘弹出后可见区域变矮，让光标保持可见
        if bounds.height != lastHeight {
            lastHeight = bounds.height
            if isFirstResponder { scrollRangeToVisible(selectedRange) }
        }
    }

    override func paste(_ sender: Any?) {
        guard let string = UIPasteboard.general.string else { return }
        insertText(string.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n"))
    }
}

/// 把当前标签自己的文本框放进界面
struct EditorHost: UIViewRepresentable {
    let doc: Doc

    func makeUIView(context: Context) -> UIView { UIView() }

    func updateUIView(_ host: UIView, context: Context) {
        guard doc.editor.superview !== host else { return }
        host.subviews.forEach { $0.removeFromSuperview() }
        doc.editor.frame = host.bounds
        doc.editor.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.addSubview(doc.editor)
    }
}
