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

  /// What another chat asks he hasn't read yet, also when it is the same, word for word.
  @Test(arguments: [3, 60])
  func theSameTextOfAnotherRequestIsReadAnew(lines: Int) {
    let first = content(lines), shown = shown(first)
    if lines > 3 { #expect(shown.scrollToTheEnd()) }
    #expect(shown.said == [read(first)])
    guard case let .card(page) = first else { return }
    let second = CardContent.card(CardPage(id: .init(feature: "claude", card: "merge"), card: page.card, isReady: false))
    shown.show(second)
    if lines > 3 {
      #expect(shown.said.count == 1)
      #expect(shown.scrollToTheEnd())
    }
    #expect(shown.said.count == 2 && shown.said.last == read(second))
  }

  /// At the end, where all of it counts as read, the last line is as light as any other: it stands above the fade.
  @Test
  func theLastLineIsReadInFullLight() throws {
    let shown = shown(layout.content(layout.permission(Array(repeating: "rm -rf ~", count: 60)), isRead: false))
    #expect(shown.scrollToTheEnd())
    let view = try #require(shown.panel.contentView), picture = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
    view.cacheDisplay(in: view.bounds, to: picture)
    // From below the text above the box to above the line under it, where the letters of the box stand.
    let scale = picture.pixelsHigh / Int(view.bounds.height), rows = (135 * scale)..<((picture.pixelsHigh / scale - 125) * scale)
    let light = rows.map { y in
      (60 * scale..<110 * scale).map { picture.colorAt(x: $0, y: y)?.usingColorSpace(.sRGB)?.brightnessComponent ?? 0 }.max() ?? 0
    }
    let line = Int(content(2).size(at: layout.place).height - content(1).size(at: layout.place).height) * scale
    let end = try #require(light.lastIndex { $0 > 0.2 })
    #expect(end > 2 * line)
    for row in (end - line + 1)...end { #expect(abs(light[row] - light[row - line]) < 0.05) }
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
    // An arrow is only a mark, so a text can't say where it leads.
    #expect(marked(plain("→ a", " b")) == 2 * one && marked([.init(text: " a", kind: .place)]) > 0)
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
