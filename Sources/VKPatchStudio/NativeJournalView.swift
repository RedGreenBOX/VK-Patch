#if os(macOS)
import AppKit
import SwiftUI
import PatchCore

// Native TextKit 1 keeps one selectable document, instead of independent
// SwiftUI Text rows competing with a continuously animated ScrollViewReader.
private final class JournalTextView: NSTextView {
    var onManualReview: (() -> Void)?
    override func mouseDown(with event: NSEvent) {
        onManualReview?()
        super.mouseDown(with: event)
    }
    override func keyDown(with event: NSEvent) {
        // Navigation and keyboard selection pause following; copying does not.
        if [115,116,119,121,123,124,125,126].contains(Int(event.keyCode)) ||
            (event.modifierFlags.contains(.command) && event.charactersIgnoringModifiers?.lowercased() == "a") {
            onManualReview?()
        }
        super.keyDown(with: event)
    }
}

private final class JournalScrollView: NSScrollView {
    var onManualReview: (() -> Void)?
    private var sizing = false
    private var lastWidth: CGFloat = -1
    override func layout() {
        super.layout()
        if abs(contentSize.width - lastWidth) > 0.5 { updateDocumentSize() }
    }

    func updateDocumentSize() {
        guard !sizing, let text = documentView as? NSTextView,
              let container = text.textContainer, let manager = text.layoutManager else { return }
        sizing = true
        defer { sizing = false }
        let width = max(1, contentSize.width)
        lastWidth = width
        if abs(text.frame.width - width) > 0.5 {
            text.setFrameSize(NSSize(width: width, height: text.frame.height))
        }
        manager.ensureLayout(for: container)
        let height = max(contentSize.height, ceil(manager.usedRect(for: container).maxY + 2 * text.textContainerInset.height + 2))
        if abs(text.frame.height - height) > 0.5 {
            text.setFrameSize(NSSize(width: width, height: height))
        }
    }

    override func scrollWheel(with event: NSEvent) {
        if event.scrollingDeltaY != 0 || event.scrollingDeltaX != 0 { onManualReview?() }
        super.scrollWheel(with: event)
    }
}

struct NativeJournalView: NSViewRepresentable {
    let lines: [JournalLine]
    let renderKey: String
    let active: Bool
    let following: Bool
    let animate: Bool
    let timestamps: Bool
    let fontSize: CGFloat
    let jump: Int
    let onManualReview: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = JournalScrollView()
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
        scroll.drawsBackground = false

        let storage = NSTextStorage()
        let layout = NSLayoutManager()
        storage.addLayoutManager(layout)
        let container = NSTextContainer(containerSize: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        container.heightTracksTextView = false
        container.lineFragmentPadding = 3
        layout.addTextContainer(container)

        let text = JournalTextView(frame: scroll.contentView.bounds, textContainer: container)
        text.isEditable = false
        text.isSelectable = true
        text.isRichText = false
        text.importsGraphics = false
        text.allowsUndo = false
        text.drawsBackground = false
        text.isVerticallyResizable = true
        text.isHorizontallyResizable = false
        text.autoresizingMask = [.width]
        text.minSize = NSSize(width: 0, height: 0)
        text.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        text.textContainerInset = NSSize(width: 9, height: 9)
        text.setAccessibilityLabel("Журнал выполнения. Выделение текста и копирование")
        scroll.documentView = text

        let coordinator = context.coordinator
        // The text system owns its layout chain from the storage downward.
        // Keep the storage alive for the lifetime of the representable.
        coordinator.storage = storage
        coordinator.text = text
        coordinator.scroll = scroll
        coordinator.onManualReview = onManualReview
        scroll.onManualReview = { [weak coordinator] in coordinator?.manualReview() }
        text.onManualReview = { [weak coordinator] in coordinator?.manualReview() }
        coordinator.liveScrollObserver = NotificationCenter.default.addObserver(
            forName: NSScrollView.willStartLiveScrollNotification, object: scroll, queue: .main
        ) { [weak coordinator] _ in
            MainActor.assumeIsolated { coordinator?.manualReview() }
        }
        text.delegate = coordinator
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        let coordinator = context.coordinator
        coordinator.onManualReview = onManualReview
        coordinator.update(self)
    }

    static func dismantleNSView(_ nsView: NSScrollView, coordinator: Coordinator) {
        coordinator.stop()
    }

    @MainActor final class Coordinator: NSObject, NSTextViewDelegate {
        var storage: NSTextStorage?
        weak var text: NSTextView?
        weak var scroll: NSScrollView?
        var onManualReview: (() -> Void)?
        var liveScrollObserver: NSObjectProtocol?
        private var count = 0
        private var first: JournalLine?
        private var last: JournalLine?
        private var style = ""
        private var previousFollowing = false
        private var previousJump: Int?
        private var suppressFollow = false
        private var updating = false
        private var fade: Timer?
        private var highlighted: NSRange?
        private let clock: DateFormatter = {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "HH:mm:ss"
            return formatter
        }()

        func manualReview() {
            guard !updating else { return }
            suppressFollow = true
            onManualReview?()
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            if !updating, (text?.selectedRange().length ?? 0) > 0 { manualReview() }
        }

        func stop() {
            if let observer = liveScrollObserver { NotificationCenter.default.removeObserver(observer) }
            liveScrollObserver = nil
            clearHighlight()
            text?.delegate = nil
            storage = nil
        }

        func update(_ parent: NativeJournalView) {
            guard let text, let storage = text.textStorage, let scroll else { return }
            let key = parent.renderKey + "|" + String(describing: parent.fontSize) + "|" + String(parent.timestamps)
            let append = JournalViewportPolicy.canAppend(previousCount: count, first: first, last: last,
                                                           to: parent.lines, sameStyle: style == key)
            let changed = !append || parent.lines.count != count
            let explicitJump = previousJump.map { $0 != parent.jump } ?? false
            let resumed = parent.following && !previousFollowing
            if explicitJump || resumed { suppressFollow = false }
            let selection = text.selectedRanges
            let hasSelection = selection.contains { $0.rangeValue.length > 0 }
            let reveal = JournalViewportPolicy.shouldRevealTail(explicitJump: explicitJump, active: parent.active,
                following: parent.following && !suppressFollow, hasSelection: hasSelection,
                appended: changed, resumed: resumed)
            let oldOrigin = scroll.contentView.bounds.origin
            updating = true
            defer { updating = false }
            if changed {
                if !append { clearHighlight() }
                let start = append ? count : 0
                let additions = NSMutableAttributedString(string: "")
                let formatting = LineStyle(size: parent.fontSize)
                for line in parent.lines.dropFirst(start) {
                    additions.append(format(line, style: formatting, timestamps: parent.timestamps))
                }
                let offset = append ? storage.length : 0
                storage.beginEditing()
                if append { storage.append(additions) }
                else { storage.setAttributedString(additions) }
                storage.endEditing()
                (scroll as? JournalScrollView)?.updateDocumentSize()
                if append {
                    // Insertion at EOF must not expand the user's selection.
                    if text.selectedRanges != selection { text.selectedRanges = selection }
                } else {
                    text.setSelectedRange(NSRange(location: 0, length: 0))
                }
                if append && parent.active && parent.animate && additions.length > 0 && !hasSelection {
                    highlight(NSRange(location: offset, length: additions.length))
                }
                count = parent.lines.count; first = parent.lines.first; last = parent.lines.last; style = key
            }
            if reveal && (changed || explicitJump || resumed) {
                // One non-animated scroll, only after the actual append/layout.
                // Never start competing scroll animations.
                if let container = text.textContainer { text.layoutManager?.ensureLayout(for: container) }
                text.scrollRangeToVisible(NSRange(location: storage.length, length: 0))
            } else if changed && append {
                // Keep the user's viewport while new lines arrive. No scrolling
                // on timer ticks, completion, filtering or unchanged redraws.
                let clip = scroll.contentView
                let point = clip.constrainBoundsRect(NSRect(origin: oldOrigin, size: clip.bounds.size)).origin
                if clip.bounds.origin != point {
                    clip.scroll(to: point)
                    scroll.reflectScrolledClipView(clip)
                }
            }
            previousFollowing = parent.following
            previousJump = parent.jump
            if !parent.active || !parent.animate { clearHighlight() }
        }

        private struct LineStyle {
            let font: NSFont
            let strong: NSFont
            let paragraph: NSParagraphStyle

            init(size: CGFloat) {
                let font = NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
                let strong = NSFont.monospacedSystemFont(ofSize: size, weight: .semibold)
                let paragraph = NSMutableParagraphStyle()
                paragraph.minimumLineHeight = ceil(max(font.ascender - font.descender + font.leading,
                                                         strong.ascender - strong.descender + strong.leading))
                paragraph.lineSpacing = 3
                paragraph.paragraphSpacing = 4
                paragraph.lineBreakMode = .byCharWrapping
                self.font = font
                self.strong = strong
                self.paragraph = paragraph.copy() as! NSParagraphStyle
            }
        }

        private func format(_ line: JournalLine, style: LineStyle, timestamps: Bool) -> NSAttributedString {
            let font = style.font, strong = style.strong, paragraph = style.paragraph
            let color: NSColor
            let prefix: String
            switch line.level {
            case .stage: color = .systemBlue; prefix = "◆ "
            case .success: color = .systemGreen; prefix = "✓ "
            case .warning: color = .systemOrange; prefix = "! "
            case .error: color = .systemRed; prefix = "× "
            case .info: color = .secondaryLabelColor; prefix = "· "
            }
            let result = NSMutableAttributedString(string: "")
            if timestamps {
                result.append(NSAttributedString(string: clock.string(from: line.timestamp) + "  ",
                    attributes: [.font: font, .foregroundColor: NSColor.secondaryLabelColor, .paragraphStyle: paragraph]))
            }
            result.append(NSAttributedString(string: prefix,
                attributes: [.font: strong, .foregroundColor: color, .paragraphStyle: paragraph]))
            let important = line.level != .info
            result.append(NSAttributedString(string: line.text + "\n",
                attributes: [.font: important ? strong : font,
                             .foregroundColor: important ? color : NSColor.labelColor,
                             .paragraphStyle: paragraph]))
            return result
        }

        private func clearHighlight() {
            fade?.invalidate(); fade = nil
            if let range = highlighted { text?.layoutManager?.removeTemporaryAttribute(.backgroundColor, forCharacterRange: range) }
            highlighted = nil
        }

        private func highlight(_ range: NSRange) {
            // Fade only a bounded tail. Temporary drawing attributes do not
            // mutate the document, selection, text metrics or copy contents.
            clearHighlight()
            let length = min(range.length, 8192)
            guard let storage else { return }
            let tail = (storage.string as NSString).rangeOfComposedCharacterSequences(for:
                NSRange(location: NSMaxRange(range) - length, length: length))
            highlighted = tail
            text?.layoutManager?.addTemporaryAttribute(.backgroundColor,
                value: NSColor.systemBlue.withAlphaComponent(0.15), forCharacterRange: tail)
            let start = ProcessInfo.processInfo.systemUptime
            let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, let current = self.highlighted else { return }
                    let fraction = (ProcessInfo.processInfo.systemUptime - start) / 0.32
                    if fraction >= 1 { self.clearHighlight(); return }
                    self.text?.layoutManager?.addTemporaryAttribute(.backgroundColor,
                        value: NSColor.systemBlue.withAlphaComponent(0.15 * max(0, 1 - fraction)),
                        forCharacterRange: current)
                }
            }
            fade = timer
            RunLoop.main.add(timer, forMode: .common)
        }
    }
}
#endif
