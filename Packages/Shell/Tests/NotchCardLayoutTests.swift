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
      let model = CardPanelModel(content: content, size: size, notch: place.cutout(width: size.width))
      model.isExpanded = true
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
  }

  /// A click acts at once while another app has the keyboard, and the card never takes it.
  @Test
  func aCardTakesTheFirstClickAndNeverTheKeyboard() {
    let shown = Shown(content(card()), at: place)
    #expect(!shown.panel.canBecomeKey && !shown.panel.canBecomeMain)
    #expect(shown.click(420, 34) == .hidePressed(Self.id))
    #expect(!shown.panel.isKeyWindow)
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
