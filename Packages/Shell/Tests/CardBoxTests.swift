import AppKit
import SwiftUI
import Testing
import VortexCore

@testable import VortexShell

/// When a box says that it was read: as it stands, or once its end was in sight. In real panels off the displays.
@MainActor
struct CardBoxTests {
  typealias Action = NotchCardsFeature.Action
  let layout = NotchCardLayoutTests()

  func content(_ lines: Int, of text: String = "line") -> CardContent {
    layout.content(layout.permission((1...lines).map { "\(text) \($0)" }), isRead: false)
  }

  func shown(_ content: CardContent) -> NotchCardLayoutTests.Shown {
    .init(content, at: layout.place)
  }

  func read(_ content: CardContent) -> Action? {
    guard case let .card(page) = content, let box = page.card.box else { return nil }
    return .boxRead(page.id, box)
  }

  @Test
  func aShortTextIsReadAsItStands() {
    let content = content(3)
    #expect(shown(content).said == [read(content)])
  }

  @Test(arguments: [60, 200])
  func aLongOneOnlyAtItsEnd(lines: Int) {
    let content = content(lines), shown = shown(content)
    #expect(shown.scrollToTheEnd(0) && shown.said.isEmpty)
    #expect(shown.scrollToTheEnd(0.5) && shown.said.isEmpty)
    #expect(shown.scrollToTheEnd(0.98) && shown.said.isEmpty)
    #expect(shown.scrollToTheEnd() && shown.said == [read(content)])
  }

  /// Another text under the same id: however far he had read the last one, this one begins at its start.
  @Test
  func anotherTextIsReadAnew() {
    let shown = shown(content(3))
    let texts = [content(2), content(60), content(60, of: "row")]
    shown.show(texts[0])
    #expect(shown.said.count == 2 && shown.said.last == read(texts[0]))
    shown.show(texts[1])
    #expect(shown.scrollToTheEnd() && shown.said.count == 3 && shown.said.last == read(texts[1]))
    shown.show(texts[2])
    #expect(shown.said.count == 3)
    #expect(shown.scrollToTheEnd() && shown.said.last == read(texts[2]))
  }

  /// The rest of a long line can't pass for the next one, nor the next one for its rest: a real line has a mark in the column
  /// of − and +, and its rest has none. One alone needs no mark.
  @Test
  func everyRealLineHasItsMark() {
    /// How many points of that column are marked, on a card with nothing else there.
    func marked(_ lines: [NotchCard.Box.Line]) -> Int {
      var card = layout.card()
      (card.text, card.meters, card.box) = (nil, [], .init(lines: lines))
      card.buttons.removeAll { $0.kind == .open }
      let film = CardFilm(layout.content(card), at: layout.place)
      film.comeOut()
      film.run(1)
      return film.lights(in: CGRect(x: 26, y: 100, width: 7, height: 260)).count { $0 > 0.25 }
    }
    func plain(_ texts: String...) -> [NotchCard.Box.Line] { texts.map { .init(text: $0) } }
    let long = " " + String(repeating: "word ", count: 40), one = marked(plain(" a", " b")) / 2
    #expect(one > 8 && marked(plain(" a")) == 0)
    #expect(marked(plain(" a", " b", " c")) == 3 * one && marked(plain(long, " b", "")) == 3 * one)
    let change: [NotchCard.Box.Line] = [.init(text: long, kind: .removed), .init(text: long, kind: .added)]
    #expect((1..<2 * one).contains(marked(change)) && marked(plain(" a") + change) == one + marked(change))
  }

  /// A card is laid out once more to be measured, and before it comes out: that copy was never in sight.
  @Test
  func measuringReadsNothing() {
    var said = 0
    let view = CardContentView(content: content(3), place: layout.place) { _ in said += 1 }
    let size = NSHostingController(rootView: view).sizeThatFits(in: CGSize(width: 440, height: CardMetrics.maxHeight))
    #expect(size.height > 200 && size.height < CardMetrics.height && said == 0)
  }
}
