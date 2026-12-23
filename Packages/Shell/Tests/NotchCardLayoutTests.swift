import AppKit
import ComposableArchitecture
import SwiftUI
import Testing
import VortexCore

@testable import VortexShell

/// A card and a line of news as they are drawn: their size, and what a click does wherever it lands. The clicks go to a
/// real panel off the displays.
@MainActor
struct NotchCardLayoutTests {
  typealias Action = NotchCardsFeature.Action

  static let notch = CGRect(x: 0, y: 0, width: 185, height: 32)
  nonisolated static let huge = String(repeating: "Довге речення без кінця ", count: 100)
  static let id = NotchCardsFeature.Request.ID(feature: "claude", card: "push")

  let place = CardPlace.notch(notch, earWidth: 0)

  func card(_ buttons: [NotchCard.Button] = [.yes, .no, .open]) -> NotchCard {
    NotchCard(
      id: "push", sender: "Claude", topic: "Agents", place: "vortex", title: "Push two commits?",
      text: "The tests pass", buttons: buttons, meters: [.init(id: "week", title: "Week", value: 0.4)]
    )
  }

  func line(_ title: String, text: String? = nil) -> CardContent {
    .line(
      .init(
        id: .init(feature: "claude", line: "done"),
        line: NotchLine(id: "done", title: title, text: text, staysFor: .seconds(3)),
        cameAtTheMac: .zero
      )
    )
  }

  func content(_ card: NotchCard, index: Int = 1, count: Int = 1, isOver: Bool = false) -> CardContent {
    .card(CardPage(id: Self.id, card: card, index: index, count: count, isOver: isOver))
  }

  /// A panel with the content as the controller makes it, ordered in off the displays, and what a click there sends.
  @MainActor
  final class Shown {
    let panel: VortexPanel
    let size: CGSize
    private let sent: LockIsolated<[Action]>

    init(_ content: CardContent, at place: CardPlace) {
      size = content.size(at: place)
      let model = CardPanelModel(content: content, place: place, isOut: true)
      let sent = LockIsolated<[Action]>([])
      self.sent = sent
      panel = CardController.makePanel(model: model, send: { action in sent.withValue { $0.append(action) } }, onPointer: {})
      panel.setFrame(place.frame(for: size).offsetBy(dx: -20_000, dy: -20_000), display: true)
      panel.orderFrontRegardless()
      panel.contentView?.layoutSubtreeIfNeeded()
    }

    /// What a click `x` points from the content's left edge and `y` from its top does.
    func click(_ x: CGFloat, _ y: CGFloat) -> Action? {
      sent.setValue([])
      let shoulder = (panel.frame.width - size.width) / 2
      for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
        let event = NSEvent.mouseEvent(
          with: type, location: CGPoint(x: shoulder + x, y: panel.frame.height - y), modifierFlags: [],
          timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber, context: nil,
          eventNumber: 0, clickCount: 1, pressure: 1
        )
        if let event { panel.sendEvent(event) }
      }
      return sent.value.first
    }

    /// What two fingers going `x` points sideways over the card do.
    func swipe(by x: Int32) -> Action? {
      sent.setValue([])
      let view = panel.contentView?.hitTest(CGPoint(x: size.width / 2, y: 60))
      for (phase, x) in [(CGScrollPhase.began, x / 5), (.changed, x), (.ended, 0)] {
        let event = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: 0, wheel2: x, wheel3: 0)
        event?.setIntegerValueField(.scrollWheelEventScrollPhase, value: Int64(phase.rawValue))
        if let event = event.flatMap(NSEvent.init(cgEvent:)) { view?.scrollWheel(with: event) }
      }
      return sent.value.first
    }

    /// Scrolls to the end of what doesn't fit; false: all of it does. By an even way: `clicks` stand at odd points, and a
    /// click right on the edge between two rows is neither's.
    func scrollToTheEnd() -> Bool {
      func find(_ view: NSView) -> NSScrollView? { view as? NSScrollView ?? view.subviews.lazy.compactMap(find).first }
      guard let scroll = panel.contentView.flatMap(find), let all = scroll.documentView else { return false }
      let end = all.frame.height - scroll.contentView.bounds.height
      scroll.contentView.scroll(to: CGPoint(x: 0, y: (end / 2).rounded(.down) * 2))
      scroll.reflectScrolledClipView(scroll.contentView)
      panel.contentView?.layoutSubtreeIfNeeded()
      return true
    }

    /// What the clicks along a line do, each action once, with how many points of the line do it.
    func clicks(across y: CGFloat) -> [(action: Action, points: Int)] {
      Self.runs(stride(from: 1, to: size.width, by: 2).map { click($0, y) })
    }

    func clicks(down x: CGFloat) -> [(action: Action, points: Int)] {
      Self.runs(stride(from: 1, to: size.height, by: 2).map { click(x, $0) })
    }

    private static func runs(_ actions: [Action?]) -> [(action: Action, points: Int)] {
      actions.reduce(into: []) { runs, action in
        guard let action else { return }
        if runs.last?.action == action { runs[runs.count - 1].points += 2 } else { runs.append((action, 2)) }
      }
    }
  }

  func press(_ button: String) -> Action { .buttonPressed(Self.id, button: button) }

  // MARK: Sizes

  /// Whatever a feature writes, the card stays within its size with everything there to press.
  @Test(arguments: [huge, huge.replacing(" ", with: "")], [true, false])
  func hugeTextsStayInsideTheCard(text: String, hasTopic: Bool) {
    var card = card([.init(id: "yes", title: text, kind: .main), .init(id: "no", title: text, kind: .other),
      .init(id: "open", title: text, kind: .open)])
    card.sender = text
    card.topic = hasTopic ? text : nil
    card.place = text
    card.title = text
    card.text = text
    card.meters = ["a", "b", "c"].map { .init(id: $0, title: text, value: 0.7) }
    card.metersNote = text
    let shown = Shown(content(card, count: 2), at: place)
    #expect(shown.size.width == 440 && shown.size.height > 300 && shown.size.height <= 380)
    #expect(shown.clicks(down: 220).map(\.action) == ["yes", "no", "open"].map(press))
    #expect(shown.clicks(down: 420).map(\.action).prefix(2) == [.hidePressed(Self.id), .nextPressed])
    card.rows = [.init(id: "row", title: text, text: text, note: text)]
    let list = Shown(content(card), at: place)
    #expect(list.size.width == 440 && list.size.height <= 380)
    #expect(list.clicks(down: 220).map(\.action) == ["row", "yes", "no", "open"].map(press))
  }

  /// Rewritten while it is out, as "Done" is into "Done: 3 chats", a line keeps its outline. One row or two, it is 44 pt
  /// to click below the notch.
  @Test
  func everyLineHasTheSameSize() {
    for line in [line("Done"), line("Done", text: "All tests pass"), line(Self.huge, text: Self.huge)] {
      #expect(line.size(at: place) == CGSize(width: 400, height: 76))
    }
  }

  /// As a second request joins, only its number shows: the text under the person's eyes stays where it is.
  @Test
  func aSecondRequestMovesNothing() {
    var card = card()
    card.title = String(repeating: "Push it all? ", count: 4)
    #expect(content(card).size(at: place) == content(card, count: 2).size(at: place))
  }

  // MARK: What a click does

  /// `open` at the left, then `other`, then the main one at the far right, each 44 pt high to click.
  @Test
  func theButtonsStandInOneRow() throws {
    let shown = Shown(content(card()), at: place)
    let column = shown.clicks(down: 400)
    #expect(column.map(\.action) == [.hidePressed(Self.id), press("yes")])
    #expect(column.last?.points == 44)
    let y = shown.size.height - 65
    #expect(shown.clicks(across: y).map(\.action) == ["open", "no", "yes"].map(press))
  }

  /// However short its word, a button is 44 pt wide to click.
  @Test
  func shortAnswersAreWideEnoughToClick() {
    let short = [("yes", NotchCard.Button.Kind.main), ("no", .other), ("open", .open)]
      .map { NotchCard.Button(id: $0.0, title: "I", kind: $0.1) }
    let shown = Shown(content(card(short)), at: place)
    let row = shown.clicks(across: shown.size.height - 65)
    #expect(row.map(\.action) == ["open", "no", "yes"].map(press))
    #expect(row.map(\.points) == [44, 44, 44])
  }

  /// Too long for one row, each has a row of its own, the main one first.
  @Test
  func buttonsThatDontFitStandInARowEach() {
    let long = "A button with quite a few words in it"
    let row = content(card()).size(at: place).height
    let shown = Shown(content(card([.init(id: "yes", title: long, kind: .main), .init(id: "no", title: long, kind: .other),
      .init(id: "open", title: long, kind: .open)])), at: place)
    #expect(shown.size.height == row + 88)
    let column = shown.clicks(down: 30)
    #expect(column.map(\.action) == ["yes", "no", "open"].map(press))
    #expect(column.map(\.points) == [44, 44, 44])
  }

  /// Where the menu bar was nothing of a card or a line can be pressed: a click there is meant for a menu.
  @Test
  func nothingToPressBesideTheNotch() {
    let card = Shown(content(card(), count: 2), at: place)
    let line = Shown(line("Done"), at: place)
    for y in stride(from: CGFloat(1), to: 32, by: 5) {
      #expect(card.clicks(across: y).isEmpty && line.clicks(across: y).isEmpty)
    }
    #expect(card.click(420, 34) == .hidePressed(Self.id))
    #expect(line.click(10, 34) == .linePressed(.init(feature: "claude", line: "done")))
  }

  /// Right below Hide, 44 pt for each arrow; at an end it does nothing.
  @Test
  func theArrowsStandBelowHide() {
    let shown = Shown(content(card(), index: 2, count: 3), at: place)
    #expect(shown.clicks(across: 32 + 60).map(\.action) == [.previousPressed, .nextPressed])
    #expect(shown.clicks(across: 32 + 60).map(\.points) == [44, 44])
    let right = shown.clicks(down: 420)
    #expect(right.map(\.action) == [.hidePressed(Self.id), .nextPressed, press("yes")])
    #expect(right.map(\.points) == [40, 44, 44])
    #expect(Shown(content(card(), index: 1, count: 2), at: place).clicks(across: 32 + 60).map(\.action) == [.nextPressed])
    #expect(Shown(content(card(), index: 2, count: 2), at: place).clicks(across: 32 + 60).map(\.action) == [.previousPressed])
  }

  /// Its feature took the request back under the pointer: nothing moves, only the answers do nothing.
  @Test
  func theSwitchedOffCardKeepsItsPlace() {
    let shown = Shown(content(card(), count: 2, isOver: true), at: place)
    #expect(shown.size == content(card(), count: 2).size(at: place))
    #expect(shown.clicks(down: 420).map(\.action) == [.hidePressed(Self.id), .nextPressed])
    #expect(shown.clicks(across: shown.size.height - 65).isEmpty)
    let list = Shown(content(chats(3), isOver: true), at: place)
    #expect(list.size == content(chats(3)).size(at: place))
    #expect(list.clicks(down: 30).isEmpty)
  }

  /// A click acts at once while another app has the keyboard, and the card never takes it.
  @Test
  func aCardTakesTheFirstClickAndNeverTheKeyboard() {
    let shown = Shown(content(card()), at: place)
    #expect(!shown.panel.canBecomeKey && !shown.panel.canBecomeMain)
    #expect(shown.click(420, 34) == .hidePressed(Self.id))
    #expect(!shown.panel.isKeyWindow)
  }

  // MARK: Rows

  /// A list the person calls for.
  func chats(_ count: Int, text: String? = nil) -> NotchCard {
    NotchCard(
      id: "push", sender: "Claude", title: "Chats", text: text,
      rows: (1...count).map { .init(id: "\($0)", title: "Fix the login tests", text: "server", note: "waits 3 min") },
      isCalledFor: true
    )
  }

  let bothLimits: [NotchCard.Meter] = [
    .init(id: "fiveHour", title: "5 hours", value: 0.72, note: "Resets at 16:27"),
    .init(id: "week", title: "Week", value: 0.91, note: "Resets 24 December at 10:00"),
  ]

  /// Six stand whole under the highest notch there is, each 44 pt to click from edge to edge.
  @Test
  func sixRowsFit() {
    let shown = Shown(content(chats(6)), at: .notch(CGRect(x: 0, y: 0, width: 220, height: 38), earWidth: 0))
    let rows = shown.clicks(down: 30)
    #expect(shown.size.height <= 380 && !shown.scrollToTheEnd())
    #expect(rows.map(\.action) == (1...6).map { press("\($0)") })
    #expect(rows.map(\.points) == Array(repeating: 44, count: 6))
    #expect(shown.clicks(across: shown.size.height - 40).map(\.points) == [460])
  }

  /// With less room the rows scroll, and the limits under them stay in sight.
  @Test
  func rowsThatDontFitScroll() {
    var card = chats(6, text: "and 3 more")
    card.meters = [.init(id: "5h", title: "5 hours", value: 0.72)]
    let shown = Shown(content(card), at: place)
    let limits = shown.size.height - 34
    #expect(shown.size.height <= 380 && shown.click(30, limits) == nil)
    let atFirst = shown.clicks(down: 30)
    #expect(atFirst.map(\.action) == (1...5).map { press("\($0)") })
    #expect(atFirst.prefix(4).allSatisfy { $0.points == 44 })
    #expect(shown.scrollToTheEnd())
    let atTheEnd = shown.clicks(down: 30)
    #expect(atTheEnd.last?.action == press("6") && atTheEnd.last?.points == 44)
    #expect(atTheEnd.first?.action == press("3") && shown.click(30, limits) == nil)
  }

  /// However much room there is, the last row in sight is cut below its words: so it shows that the list goes on.
  @Test(arguments: [CGFloat(28), 32, 38], [nil, "as of 14:05"])
  func aListThatGoesOnEndsWithinARow(notch: CGFloat, asOf: String?) {
    var card = chats(6, text: "and 1 more")
    card.meters = bothLimits
    card.metersNote = asOf
    let shown = Shown(content(card), at: .notch(CGRect(x: 0, y: 0, width: 220, height: notch), earWidth: 0))
    let points = shown.clicks(down: 30).map(\.points)
    #expect(shown.size.height <= 380)
    #expect(points.count >= 4 && points.last == 32 && points.dropLast().allSatisfy { $0 == 44 }, "\(points)")
  }

  /// "and 3 more" is said after them: they begin where they would without it.
  @Test
  func theTextStandsUnderTheRows() {
    let bare = Shown(content(chats(2)), at: place)
    let shown = Shown(content(chats(2, text: "and 3 more")), at: place)
    func start(_ shown: Shown) -> CGFloat? {
      stride(from: CGFloat(40), to: 380, by: 1).first { shown.click(30, $0) == press("1") }
    }
    #expect(start(bare) != nil && start(bare) == start(shown))
    #expect(shown.size.height > bare.size.height + 12)
  }

  /// A list with nothing in it is its title alone, which keeps as far from the card's edge as at the sides.
  @Test
  func anEmptyListIsItsTitle() {
    let card = NotchCard(id: "push", sender: "Claude", title: "No open chats", isCalledFor: true)
    let title: CGFloat = 32 + 40 + 3 + 18
    #expect((title + 16...title + 24).contains(content(card).size(at: place).height))
  }

  /// One that leads nowhere is no button, though it takes the same place.
  @Test
  func aRowThatLeadsNowhereTakesNoClick() {
    var card = chats(3)
    let size = content(card).size(at: place)
    card.rows[1].isButton = false
    let shown = Shown(content(card), at: place)
    #expect(shown.size == size)
    #expect(shown.clicks(down: 30).map(\.action) == [press("1"), press("3")])
  }

  // MARK: Limits

  /// As on the chats' card, each with its reset. One without a note stands in its row like the rest, and however long
  /// their words are, they stay on the card.
  @Test
  func metersWithNotesStandInRows() {
    func height(_ notes: String?..., value: Double? = 0.7, asOf: String? = nil) -> CGFloat {
      var card = card()
      card.meters = notes.enumerated().map { .init(id: "\($0)", title: "Week", value: value, note: $1) }
      card.metersNote = asOf
      let size = content(card).size(at: place)
      #expect(size.width == 440)
      return size.height
    }
    #expect(height(nil, nil, nil) == height(nil))
    let two = height("Resets at 16:27", "Resets at 10:00")
    #expect((15...22).contains(two - height("Resets at 16:27")))
    #expect(height("Resets at 16:27", nil) == two && height("Resets at 16:27", nil, value: nil) == two)
    let three = height("a", "b", "c")
    #expect(height("a", "b", asOf: "as of 14:05") == three && height(Self.huge, Self.huge, asOf: Self.huge) == three)
  }

  /// Under the highest notch there is, and with all that can stand on the chats' card.
  @Test
  func theLimitsStayInSightUnderSixRows() {
    var card = chats(6, text: "and 3 more")
    card.meters = bothLimits
    let shown = Shown(content(card), at: .notch(CGRect(x: 0, y: 0, width: 220, height: 38), earWidth: 0))
    #expect(shown.size.height <= 380)
    // Both of them stand below what scrolls, whole.
    let rows = shown.clicks(down: 30)
    #expect(rows.map(\.action) == (1...5).map { press("\($0)") } && rows.prefix(4).allSatisfy { $0.points == 44 })
    let list = 38 + 40 + 4 + rows.map(\.points).reduce(0, +)
    #expect(shown.size.height - CGFloat(list) >= 50)
    #expect(shown.scrollToTheEnd())
    #expect(shown.clicks(down: 30).last?.action == press("6") && shown.clicks(down: 30).last?.points == 44)
  }

  // MARK: Without an answer

  @Test
  func openIsTheWhiteOneWithoutAnAnswer() {
    let alone = CardButtons([.open])
    #expect(alone.main?.id == "open" && alone.open == nil && alone.others.isEmpty)
    let all = CardButtons([.open, .yes, .no])
    #expect(all.main?.id == "yes" && all.open?.id == "open" && all.fromTheMain.map(\.id) == ["yes", "no", "open"])
    // An answer that isn't the main one keeps `open` at the left.
    #expect(CardButtons([.no, .open]).main == nil && CardButtons([.no, .open]).open?.id == "open")
  }

  // MARK: Two fingers

  /// One gesture turns the card once, however far it goes; the momentum after it, up and down, and a mouse's wheel don't.
  @Test
  func twoFingersTurnTheCardOnceForAGesture() {
    func turns(_ events: [(NSEvent.Phase, CGFloat, CGFloat)]) -> [Int] {
      var swipe = Swipe()
      return events.compactMap { swipe.step($0.0, by: CGSize(width: $0.1, height: $0.2)) }
    }
    let left: [(NSEvent.Phase, CGFloat, CGFloat)] = [(.began, -4, 0), (.changed, -20, 1), (.changed, -20, 2), (.changed, -90, 0), (.ended, 0, 0)]
    #expect(turns(left) == [1])
    #expect(turns(left + [([], -200, 0), ([], -100, 0)]) == [1])
    #expect(turns(left + left) == [1, 1])
    #expect(turns([(.began, 10, 0), (.changed, 40, 0), (.ended, 0, 0)]) == [-1])
    #expect(turns([(.began, 0, 30), (.changed, -40, 90), (.ended, 0, 0)]).isEmpty)
    #expect(turns([([], -120, 0), ([], -120, 0)]).isEmpty)
  }

  /// The gesture reaches the panel from the views over it.
  @Test
  func theGestureTurnsTheCard() {
    let shown = Shown(content(card(), index: 2, count: 3), at: place)
    #expect(shown.swipe(by: -50) == .nextPressed)
    #expect(shown.swipe(by: 50) == .previousPressed)
  }
}

extension NotchCard.Button {
  fileprivate static let yes = Self(id: "yes", title: "Push", kind: .main)
  fileprivate static let no = Self(id: "no", title: "Not yet", kind: .other)
  fileprivate static let open = Self(id: "open", title: "Open chat", kind: .open)
}
