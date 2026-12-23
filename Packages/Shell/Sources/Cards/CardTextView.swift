import SwiftUI
import VortexCore

/// The line to write in: as high as its text, up to four lines, then it scrolls. It has the caret as soon as it is there,
/// at the end of what was written before.
///
/// AppKit's own: SwiftUI's field selects all of its text on Return, on Tab and as it gets the keyboard, so the next letter
/// takes the place of the words, and it doesn't tell of an undo.
struct CardTextView: NSViewRepresentable {
  let text: String
  let onChange: (String) -> Void
  let onReturn: () -> Void

  static let font = NSFont.systemFont(ofSize: 13)

  func makeNSView(context: Context) -> NSScrollView {
    let line = Line(usingTextLayoutManager: false)
    line.string = text
    line.font = Self.font
    line.textColor = NSColor(VortexColor.primaryText)
    line.insertionPointColor = NSColor(VortexColor.primaryText)
    line.drawsBackground = false
    line.isRichText = false
    line.allowsUndo = true
    line.isVerticallyResizable = true
    line.autoresizingMask = .width
    line.textContainerInset = .zero
    line.textContainer?.lineFragmentPadding = 0
    // An answer may hold a command: "--force" stays what it is.
    line.isAutomaticQuoteSubstitutionEnabled = false
    line.isAutomaticDashSubstitutionEnabled = false
    // macOS's guess of the next words counts as written, and could go with his.
    line.inlinePredictionType = .no
    line.setAccessibilityLabel(String(localized: "Your answer", bundle: .module))
    let scroll = NSScrollView()
    scroll.documentView = line
    scroll.drawsBackground = false
    scroll.scrollerStyle = .overlay
    scroll.hasVerticalScroller = true
    return scroll
  }

  func updateNSView(_ scroll: NSScrollView, context: Context) {
    guard let line = scroll.documentView as? Line else { return }
    (line.onChange, line.onReturn) = (onChange, onReturn)
  }

  func sizeThatFits(_ proposal: ProposedViewSize, nsView scroll: NSScrollView, context: Context) -> CGSize? {
    guard let width = proposal.width, width.isFinite, width > 0, let line = scroll.documentView as? Line else { return nil }
    return CGSize(width: width, height: line.height(width: width))
  }

  final class Line: NSTextView {
    var onChange: (String) -> Void = { _ in }
    var onReturn: () -> Void = {}
    var refuse: () -> Void = NSSound.beep
    private var isShifted = false

    override func keyDown(with event: NSEvent) {
      isShifted = event.modifierFlags.contains(.shift)
      super.keyDown(with: event)
    }

    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      window?.makeFirstResponder(self)
      setSelectedRange(NSRange(location: string.utf16.count, length: 0))
    }

    /// More than anybody writes by hand isn't taken at all: a pasted file would hold up the Mac.
    override func shouldChangeText(in range: NSRange, replacementString: String?) -> Bool {
      let length = string.utf16.count - range.length + (replacementString?.utf16.count ?? 0)
      guard length <= 10_000 else {
        refuse()
        return false
      }
      return super.shouldChangeText(in: range, replacementString: replacementString)
    }

    override func didChangeText() {
      super.didChangeText()
      // A string of AppKit's own is slow to compare, and the state compares it at every letter.
      var text = string
      text.makeContiguousUTF8()
      onChange(text)
    }

    override func doCommand(by selector: Selector) {
      switch selector {
      // An input method still at a word: Return only settles that.
      case #selector(insertNewline) where hasMarkedText(): unmarkText()
      case #selector(insertNewline) where !isShifted: onReturn()
      case #selector(insertTab), #selector(insertBacktab): break
      case #selector(cancelOperation): nextResponder?.tryToPerform(selector, with: self)
      default: super.doCommand(by: selector)
      }
    }

    /// Whole lines, one to four.
    func height(width: CGFloat) -> CGFloat {
      guard let layoutManager, let textContainer else { return 0 }
      if textContainer.size.width != width { textContainer.size = CGSize(width: width, height: .greatestFiniteMagnitude) }
      layoutManager.ensureLayout(for: textContainer)
      let line = layoutManager.defaultLineHeight(for: CardTextView.font)
      return min(max(layoutManager.usedRect(for: textContainer).height, line), line * 4).rounded(.up)
    }
  }
}
