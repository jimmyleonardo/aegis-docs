import AppKit
import SwiftUI

/// Plain-text Markdown editor backed by NSTextView.
///
/// SwiftUI's `TextEditor` on macOS ignores `contentMargins`, so any inset had to be outer padding,
/// which clipped lines mid-way while scrolling and limited scrolling to the narrow text column.
/// Here the scroll view fills the pane (scroll anywhere, scrollbar at the edge) and the reading
/// column is centered with `textContainerInset`, which lives inside the scrolled content.
struct MarkdownTextView: NSViewRepresentable {
    @Binding var text: String
    var fontSize: CGFloat
    var lineSpacing: CGFloat
    var maxColumnWidth: CGFloat?
    var minHorizontalInset: CGFloat = 36
    var verticalInset: CGFloat = 18

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    func makeNSView(context: Context) -> CenteredTextScrollView {
        let scrollView = CenteredTextScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder

        let textView = NSTextView()
        textView.isRichText = false
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.drawsBackground = false
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textColor = .textColor
        textView.insertionPointColor = .textColor
        textView.delegate = context.coordinator
        textView.string = text

        scrollView.documentView = textView
        apply(to: scrollView)
        return scrollView
    }

    func updateNSView(_ scrollView: CenteredTextScrollView, context: Context) {
        context.coordinator.text = $text
        guard let textView = scrollView.documentView as? NSTextView else { return }
        if textView.string != text {
            let selection = textView.selectedRanges
            textView.string = text
            let length = (text as NSString).length
            textView.selectedRanges = selection.compactMap {
                let r = $0.rangeValue
                return r.location <= length ? NSValue(range: NSRange(location: r.location, length: min(r.length, length - r.location))) : nil
            }
        }
        apply(to: scrollView)
    }

    private func apply(to scrollView: CenteredTextScrollView) {
        guard let textView = scrollView.documentView as? NSTextView else { return }
        let font = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = lineSpacing
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .paragraphStyle: paragraph, .foregroundColor: NSColor.textColor]
        if textView.font != font || textView.defaultParagraphStyle != paragraph {
            textView.font = font
            textView.defaultParagraphStyle = paragraph
            textView.typingAttributes = attrs
            if let storage = textView.textStorage, storage.length > 0 {
                storage.addAttributes(attrs, range: NSRange(location: 0, length: storage.length))
            }
        }
        scrollView.maxColumnWidth = maxColumnWidth
        scrollView.minHorizontalInset = minHorizontalInset
        scrollView.verticalInset = verticalInset
        scrollView.needsLayout = true
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var text: Binding<String>
        init(text: Binding<String>) { self.text = text }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            if text.wrappedValue != textView.string { text.wrappedValue = textView.string }
        }
    }
}

/// Recomputes the text inset whenever the pane resizes so the column stays centered.
final class CenteredTextScrollView: NSScrollView {
    var maxColumnWidth: CGFloat?
    var minHorizontalInset: CGFloat = 36
    var verticalInset: CGFloat = 18

    override func tile() {
        super.tile()
        guard let textView = documentView as? NSTextView else { return }
        let width = contentSize.width
        var horizontal = minHorizontalInset
        if let maxColumnWidth {
            horizontal = max(minHorizontalInset, (width - maxColumnWidth) / 2 + minHorizontalInset)
        }
        let inset = NSSize(width: horizontal, height: verticalInset)
        if textView.textContainerInset != inset { textView.textContainerInset = inset }
        if textView.frame.width != width { textView.setFrameSize(NSSize(width: width, height: textView.frame.height)) }
    }
}
