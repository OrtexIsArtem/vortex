import AppKit
import ComposableArchitecture
import SwiftUI
import Testing
import VortexCore

@testable import VortexShell

/// The line to write in on a card, in a real panel off the displays: the keys go to that panel alone.
@MainActor
struct CardLineTests {
  typealias Shown = NotchCardLayoutTests.Shown
  typealias Action = NotchCardsFeature.Action

  private static let id = NotchCardLayoutTests.id
  private static let place = CardPlace.notch(NotchCardLayoutTests.notch, earWidth: 0)

  private static func content(isWriting: Bool = true, draft: String = "") -> CardContent {
    .card(CardPage(id: id, card: .words("push"), isWriting: isWriting, draft: draft, takesWords: true))
  }

  /// A card written on, and its line with the caret.
  @MainActor private final class Written {
    let shown: Shown
    let line: CardTextView.Line

    init(draft: String = "") throws {
      shown = Shown(CardLineTests.content(draft: draft), at: CardLineTests.place)
      line = try #require(shown.panel.firstResponder as? CardTextView.Line)
    }

    func key(_ characters: String, _ code: UInt16 = 0, _ flags: NSEvent.ModifierFlags = []) {
      let event = NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
        windowNumber: shown.panel.windowNumber, context: nil, characters: characters, charactersIgnoringModifiers: characters,
        isARepeat: false, keyCode: code
      )
      if let event { shown.panel.sendEvent(event) }
    }
  }

  private static let sent = Action.buttonPressed(id, button: "write")

  @Test func returnSendsAndShiftReturnGoesOnBelow() throws {
    let card = try Written()
    card.key("a")
    card.key("\r", 36, .shift)
    card.key("b")
    #expect(card.shown.said == ["a", "a\n", "a\nb"].map { .typed(Self.id, $0) })
    card.key("\r", 36)
    card.key("\u{3}", 76, .numericPad)
    #expect(card.shown.said.suffix(2) == [Self.sent, Self.sent] && card.line.string == "a\nb")
  }

  @Test func tabDoesNothingAndEscGoesBack() throws {
    let card = try Written(draft: "так")
    card.key("\t", 48)
    card.key("\u{19}", 48, .shift)
    #expect(card.shown.said.isEmpty && card.line.string == "так")
    card.key("\u{1b}", 53)
    #expect(card.shown.said == [.writingEnded])
  }

  /// They are meant for the app in front, whose menu bar it is. ⌘W first: ⌘Q would end the tests.
  @Test func quitAndCloseOnlyCloseTheLine() throws {
    let card = try Written(draft: "так")
    for (key, code) in [("w", 13), ("q", 12)] as [(String, UInt16)] {
      let event = try #require(NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0, windowNumber: card.shown.panel.windowNumber,
        context: nil, characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: code
      ))
      try #require(card.shown.panel.performKeyEquivalent(with: event))
    }
    #expect(card.shown.said == [.writingEnded, .writingEnded])
  }

  /// No word goes that he didn't write, and a command stays what it is.
  @Test func macOSPutsNothingIn() throws {
    let line = try Written().line
    #expect(line.inlinePredictionType == .no && !line.isAutomaticDashSubstitutionEnabled && !line.isAutomaticQuoteSubstitutionEnabled)
  }

  /// As Japanese or a dead key leaves them: Return is the input method's first.
  @Test func returnOnlySettlesLettersThatWait() throws {
    let card = try Written()
    card.line.setMarkedText("にほん", selectedRange: NSRange(location: 3, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
    // The arrow would send them as they stand there.
    #expect(card.shown.said == [.typed(Self.id, "にほん")])
    card.line.doCommand(by: #selector(NSResponder.insertNewline))
    #expect(!card.line.hasMarkedText() && card.line.string == "にほん" && !card.shown.said.contains(Self.sent))
    card.line.doCommand(by: #selector(NSResponder.insertNewline))
    #expect(card.shown.said.last == Self.sent)
  }

  @Test func moreThanAnybodyWritesIsRefusedWhole() throws {
    let card = try Written(draft: String(repeating: "a", count: 9_999))
    var refusals = 0
    card.line.refuse = { refusals += 1 }
    card.line.insertText("bc", replacementRange: card.line.selectedRange())
    #expect(refusals == 1 && card.line.string.count == 9_999 && card.shown.said.isEmpty)
    card.line.insertText("b", replacementRange: card.line.selectedRange())
    #expect(refusals == 1 && card.line.string.count == 10_000)
  }

  /// The card is black in both themes: so his words are light in both.
  @Test func hisWordsAreLightInTheLightThemeToo() throws {
    let card = try Written(draft: "так")
    card.shown.panel.appearance = NSAppearance(named: .aqua)
    card.shown.panel.contentView?.layoutSubtreeIfNeeded()
    #expect(card.line.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua)
  }

  @Test func itGoesOnWithTheDraftAndTellsOfAnUndo() throws {
    let card = try Written(draft: "так")
    card.key("!")
    #expect(card.shown.said == [.typed(Self.id, "так!")])
    card.line.undoManager?.undo()
    #expect(card.shown.said.last == .typed(Self.id, "так"))
  }

  /// The card is as high with the line as with the answers; it grows with the words to four lines of them.
  @Test func theCardGrowsWithTheWordsToFourLines() {
    func height(_ content: CardContent) -> CGFloat { content.size(at: Self.place).height }
    func lines(_ count: Int) -> CGFloat { height(Self.content(draft: Array(repeating: "a", count: count).joined(separator: "\n"))) }
    #expect(height(Self.content(isWriting: false)) == height(Self.content()) && lines(1) == height(Self.content()))
    #expect(lines(2) - lines(1) == 16 && lines(4) - lines(1) == 48 && lines(9) == lines(4))
  }

  /// "Draft…" takes the room of the button's own word, and that one its: a row that just fits mustn't become a stack as he
  /// leaves some words, with the white answer where "Open chat" was.
  @Test(arguments: [false, true]) func leavingADraftMovesNothing(proposes: Bool) {
    func content(_ letters: Int, draft: String) -> CardContent {
      var card = NotchCard.words("push")
      card.buttons.removeAll { $0.kind == .other || $0.kind == .main && !proposes }
      card.buttons[0].title = String(repeating: "a", count: letters)
      card.buttons[card.buttons.count - 1].title = "Something else…"
      return .card(CardPage(id: Self.id, card: card, draft: draft, takesWords: true))
    }
    let moved = (1...60).filter { content($0, draft: "").size(at: Self.place) != content($0, draft: "так").size(at: Self.place) }
    #expect(moved.isEmpty)
    let rows = ["", "так"].map { draft in
      let shown = Shown(content(1, draft: draft), at: Self.place)
      return shown.clicks(across: shown.size.height - 30).map { "\($0.points) pt: \($0.action)" }
    }
    #expect(rows[0] == rows[1] && rows[0].count == (proposes ? 3 : 2))
  }

  /// It grows as the same line, with the caret where he writes, also with Reduce Motion, where what is new fades in.
  @Test(arguments: [false, true]) func theLineStaysTheSameAsItGrows(reduceMotion: Bool) throws {
    let model = CardPanelModel(content: Self.content(draft: "a"), place: Self.place, isOut: true)
    let panel = VortexPanel(
      acceptsKey: false, root: NSView(), content: CardPanelView(model: model) { _ in }.environment(\.isReduceMotionForced, reduceMotion)
    )
    defer { panel.close() }
    panel.setFrame(CGRect(x: -20_000, y: -20_000, width: 500, height: 560), display: true)
    panel.orderFrontRegardless()
    panel.contentView?.layoutSubtreeIfNeeded()
    let line = try #require(panel.firstResponder as? CardTextView.Line)
    let grown = Self.content(draft: "a\nb")
    model.show(grown, size: grown.size(at: Self.place))
    panel.contentView?.layoutSubtreeIfNeeded()
    #expect(panel.firstResponder === line && line.window === panel)
  }

  /// Above options that scroll it takes its room from them alone: a card that got lower would lift it under his hands.
  @Test(arguments: [[4, 4, 4, 4], [3, 4, 5, 3], [3, 3, 6, 6]]) func theLineNeverHops(details: [Int]) {
    let layout = NotchCardLayoutTests()
    var card = layout.question(layout.lines(2), details.map(layout.lines))
    card.buttons.append(.init(id: "write", title: "Other…", kind: .write))
    let heights = (1...4).map { count in
      let page = CardPage(id: Self.id, card: card, isWriting: true, draft: layout.lines(count), takesWords: true)
      return CardContent.card(page).size(at: layout.highNotch).height
    }
    #expect(heights == heights.sorted())
  }

  /// Under options that don't fit the line stays in sight with all of the question, however much he writes: they scroll above it
  /// and end within the words of one.
  @Test(arguments: [0, 1, 4])
  func theLineStandsBelowTheOptions(lines count: Int) {
    let layout = NotchCardLayoutTests()
    var card = layout.question(layout.lines(8), [12, 9, 3, 12].map(layout.lines))
    card.buttons.append(.init(id: "write", title: "Other…", kind: .write))
    func shown(isWriting: Bool) -> Shown {
      let page = CardPage(id: Self.id, card: card, isWriting: isWriting, draft: layout.lines(count), takesWords: true)
      return Shown(.card(page), at: layout.highNotch)
    }
    /// The options in sight, how far below the card's edge they begin, and what stands below them.
    func column(_ shown: Shown) -> (answers: ArraySlice<(action: Action, points: Int)>, start: CGFloat?, below: Action?) {
      let clicks = shown.clicks(down: 30)
      let start = stride(from: 1, to: shown.size.height, by: 2).first { shown.click(30, $0) == layout.press("0") }
      return (clicks.dropLast(), start, clicks.last?.action)
    }
    let (written, before) = (shown(isWriting: true), column(shown(isWriting: false)))
    let after = column(written)
    #expect(written.size.height <= 560 && after.below == .writingEnded && before.below == layout.press("open"))
    #expect(after.start != nil && after.start == before.start)
    #expect(after.answers.map(\.action) == after.answers.indices.map { layout.press("\($0)") } && !after.answers.isEmpty)
    #expect(after.answers.last.map { $0.points >= 30 } == true)
    #expect(written.scrollToTheEnd())
    #expect(written.clicks(down: 30).map(\.action).suffix(2) == [layout.press("3"), .writingEnded])
  }

  /// The way back from the card's edge on, then the words, then the arrow: 44 pt high each, and each 36 wide at least.
  @Test func backAndTheArrowAreEasyToHit() throws {
    let card = try Written(draft: "так")
    let across = card.shown.clicks(across: card.shown.size.height - 30)
    #expect(across.map(\.action) == [.writingEnded, Self.sent])
    #expect(across[0].points >= 44 && across[1].points >= 36)
    let empty = try Written()
    #expect(empty.shown.clicks(across: empty.shown.size.height - 30).map(\.action) == [.writingEnded])
  }
}
