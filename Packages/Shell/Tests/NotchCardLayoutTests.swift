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
  /// The highest there is, where a card has the least room.
  let highNotch = CardPlace.notch(CGRect(x: 0, y: 0, width: 220, height: 38), earWidth: 0)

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

  func content(
    _ card: NotchCard, index: Int = 1, count: Int = 1, isOver: Bool = false, isRead: Bool = true, ticks: Set<String> = []
  ) -> CardContent {
    .card(CardPage(id: Self.id, card: card, index: index, count: count, isOver: isOver, isReady: isRead, ticks: ticks))
  }

  /// A panel with the content as the controller makes it, ordered in off the displays, and what a click there sends.
  @MainActor
  final class Shown {
    let panel: VortexPanel
    let size: CGSize
    private let model: CardPanelModel
    private let sent: LockIsolated<[Action]>

    init(_ content: CardContent, at place: CardPlace) {
      size = content.size(at: place)
      let model = CardPanelModel(content: content, place: place, isOut: true)
      self.model = model
      let sent = LockIsolated<[Action]>([])
      self.sent = sent
      panel = CardController.makePanel(model: model, send: { action in sent.withValue { $0.append(action) } }, onPointer: { _ in })
      panel.setFrame(place.frame(for: size).offsetBy(dx: -20_000, dy: -20_000), display: true)
      panel.orderFrontRegardless()
      panel.contentView?.layoutSubtreeIfNeeded()
    }

    /// What a click `x` points from the content's left edge and `y` from its top does.
    func click(_ x: CGFloat, _ y: CGFloat) -> Action? {
      sent.setValue([])
      let place = CGPoint(x: (panel.frame.width - size.width) / 2 + x, y: panel.frame.height - y)
      // His line follows a press in a loop of its own, which on macOS 26 waits for the system's mouse-up for ever: its points
      // aren't clicked, as no button sits there.
      if panel.contentView?.hitTest(place) is NSTextView { return nil }
      for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
        let event = NSEvent.mouseEvent(
          with: type, location: place, modifierFlags: [],
          timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber, context: nil,
          eventNumber: 0, clickCount: 1, pressure: 1
        )
        if let event { panel.sendEvent(event) }
      }
      return sent.value.first
    }

    /// What two fingers do that go `x` points sideways and `y` up or down, from a point `height` below the card's top.
    func swipe(by x: Int32, _ y: Int32 = 0, at height: CGFloat = 60) -> Action? {
      sent.setValue([])
      for (phase, part) in [(CGScrollPhase.began, 5), (.changed, 1), (.ended, .max)] as [(CGScrollPhase, Int32)] {
        let event = CGEvent(
          scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: y / part, wheel2: x / part, wheel3: 0
        )
        event?.setIntegerValueField(.scrollWheelEventScrollPhase, value: Int64(phase.rawValue))
        // An event of no window has its place on the screen, which the panel takes for one of its own.
        event?.location = CGPoint(x: panel.frame.width / 2, y: (NSScreen.screens.first?.frame.height ?? 0) - panel.frame.height + height)
        if let event = event.flatMap(NSEvent.init(cgEvent:)) { panel.sendEvent(event) }
      }
      return sent.value.first
    }

    /// What the card has said since the last click or swipe.
    var said: [Action] { sent.value }

    /// Something else comes in the same panel, at once.
    func show(_ content: CardContent) {
      var transaction = Transaction()
      transaction.disablesAnimations = true
      withTransaction(transaction) { model.show(content, size: content.size(at: model.place)) }
      panel.contentView?.layoutSubtreeIfNeeded()
    }

    /// The pointer goes there, from the content's top left corner.
    func point(_ x: CGFloat, _ y: CGFloat) { model.movePointer(to: CGPoint(x: x, y: y), in: size.width) }

    /// All that scrolls on it, from the top.
    var scrolls: [NSScrollView] {
      func find(_ view: NSView) -> [NSScrollView] { (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap(find) }
      return panel.contentView.map(find) ?? []
    }

    /// Scrolls to the end of what doesn't fit, or so much of the way there; false: all of it does. By an even way: `clicks`
    /// stand at odd points, and a click right on the edge between two rows is neither's.
    func scrollToTheEnd(_ part: CGFloat = 1) -> Bool {
      guard let scroll = scrolls.first, let all = scroll.documentView else { return false }
      let end = (all.frame.height - scroll.contentView.bounds.height) * part
      scroll.contentView.scroll(to: CGPoint(x: 0, y: (end / 2).rounded(.up) * 2))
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
    #expect(shown.size.width == 440 && shown.size.height > 300 && shown.size.height <= 560)
    #expect(shown.clicks(down: 220).map(\.action) == ["yes", "no", "open"].map(press))
    #expect(shown.clicks(down: 420).map(\.action).prefix(2) == [.hidePressed(Self.id), .nextPressed])
    card.rows = [.init(id: "row", title: text, text: text, note: text)]
    let list = Shown(content(card), at: place)
    #expect(list.size.width == 440 && list.size.height <= 560)
    #expect(list.clicks(down: 220).map(\.action) == ["row", "yes", "no", "open"].map(press))
  }

  /// Where a click answers, all of the question stands there: three lines large, more of them smaller. Where nothing answers,
  /// and beyond what the bridge lets pass, it ends after three.
  @Test
  func aQuestionStandsThereWhole() {
    func height(_ count: Int, buttons: [NotchCard.Button] = [.open], rows: Int = 2) -> CGFloat {
      var card = question(lines(count), Array(repeating: "", count: rows))
      card.buttons = buttons
      return content(card).size(at: place).height
    }
    /// The same words alone.
    func text(_ count: Int, _ size: CGFloat) -> CGFloat {
      let text = Text(verbatim: lines(count)).font(.system(size: size, weight: .semibold))
      return NSHostingController(rootView: text).sizeThatFits(in: CGSize(width: 440, height: 1000)).height
    }
    let answers: [NotchCard.Button] = [.yes, .no, .open]
    // The rows keep their distance from a long one, as the buttons do.
    #expect(abs(height(3) - height(1) - (3 + text(3, 15) + 8 - 44)) <= 1)
    for count in [4, 5, 9] {
      let more = text(count, 13) - text(3, 15)
      #expect(abs(height(count) - height(3) - more) <= 1)
      #expect(abs(height(count, buttons: answers, rows: 0) - height(3, buttons: answers, rows: 0) - more) <= 1)
    }
    #expect(height(9, rows: 0) == height(3, rows: 0))
    // Not one letter less than the bridge lets pass.
    func words(_ count: Int) -> CGFloat {
      content(question(String(String(repeating: "Чому так? ", count: 100).prefix(count - 1)) + "?", ["a"])).size(at: place).height
    }
    #expect(words(NotchCard.longestTitle) > words(400) + 60 && words(NotchCard.longestTitle + 1) < words(200))
  }

  /// An answer says all that the click sends and what it means; the more there is, the higher its row.
  @Test
  func anAnswerStandsThereWhole() {
    func height(_ title: String, _ detail: String?) -> CGFloat {
      var card = question("Which?", [])
      card.rows = [.init(id: "0", title: title, detail: detail), .init(id: "1", title: "Other")]
      return content(card).size(at: place).height
    }
    let line = height("a", "b\nc\nd") - height("a", "b\nc")
    #expect(line == 15 && height("a", "b") == height("a", nil) && height("a", "b\nc") == height("a", "b") + line)
    #expect(height("a", String(repeating: "Довге речення ", count: 30)) >= height("a", "b") + 5 * line)
    #expect(height(String(repeating: "Ш", count: NotchCard.longestAnswer), "b") == height("a", "b") + 16)
    // Of the person's own list each is one line, whatever its name is.
    var list = chats(2)
    list.rows[0].title = Self.huge
    #expect(content(list).size(at: place) == content(chats(2)).size(at: place))
  }

  /// A button with more words than a row holds goes on in the next line, up to what the bridge lets pass.
  @Test
  func aButtonStandsThereWhole() {
    func height(_ title: String) -> CGFloat {
      content(card([.init(id: "yes", title: title, kind: .main), .init(id: "no", title: "No", kind: .other)])).size(at: place).height
    }
    func letters(_ count: Int) -> CGFloat { height(String(repeating: "Ш", count: count)) }
    #expect(height("a\nb\nc") == height("a\nb") + 16)
    #expect(letters(NotchCard.longestAnswer) > letters(NotchCard.longestAnswer + 1))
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

  /// However short its word, a button is 44 pt wide to click, and the main one has room for the one who waits on it.
  @Test
  func shortAnswersAreWideEnoughToClick() {
    let short = [("yes", NotchCard.Button.Kind.main), ("no", .other), ("open", .open)]
      .map { NotchCard.Button(id: $0.0, title: "I", kind: $0.1) }
    let shown = Shown(content(card(short)), at: place)
    let row = shown.clicks(across: shown.size.height - 65)
    #expect(row.map(\.action) == ["open", "no", "yes"].map(press))
    #expect(row.map(\.points) == [44, 44, 56])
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
    let shown = Shown(content(chats(6)), at: highNotch)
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

  /// Claude's question with its options: what each means, a text of lines.
  func question(_ title: String, _ details: [String]) -> NotchCard {
    var card = card([.open])
    card.title = title
    card.text = nil
    card.rows = details.enumerated().map { .init(id: "\($0)", title: "Answer \($0)", detail: $1.isEmpty ? nil : $1) }
    return card
  }

  func lines(_ count: Int) -> String { Array(repeating: "Why not", count: count).joined(separator: "\n") }

  /// As long as his are: all of it is in sight at once, under the highest notch.
  @Test
  func aRealQuestionFits() {
    var card = question(
      """
      Стрічка чатів у чілці може показувати всі відкриті чати або лише ті, що чекають на вас чи щойно закінчили. Перше корисніше, \
      коли чатів мало, друге не заважає, коли їх багато. Як зробити за замовчуванням, поки налаштувань для цього немає?
      """,
      [
        """
        Показує кожен відкритий чат, навіть якщо він мовчить уже годину. Ви завжди бачите, скільки їх і де вони, але список \
        швидко стає довгим: шість рядків видно одразу, решту доведеться гортати, і те, що чекає, може загубитися серед решти.
        """,
        """
        Лише ті, де потрібні ви, і ті, що закінчили за останню годину. Список короткий, але чату, який просто працює, у ньому \
        немає: щоб побачити його, треба відкрити Claude або почекати.
        """,
        "Спершу ті, що чекають, далі всі інші, найновіші вгорі. Нічого не губиться, але список усе одно буває довгим.",
      ]
    )
    card.meters = [.init(id: "5h", title: "5 hours", value: 0.72), .init(id: "week", title: "Week", value: 0.4)]
    let shown = Shown(content(card), at: highNotch)
    #expect(shown.size.height > 380 && shown.size.height <= 560 && !shown.scrollToTheEnd(), "\(shown.size)")
    #expect(shown.clicks(down: 30).map(\.action) == ["0", "1", "2", "open"].map(press))
  }

  /// More than fits scrolls under the question, which stays with the way to the chat and the limits. However high the rows are,
  /// the last one in sight ends within its words.
  @Test(arguments: 1...12)
  func answersThatDontFitScroll(lines count: Int) {
    let details = [count, 9, 3, 12].map { lines($0) }
    let shown = Shown(content(question(lines(8), details)), at: highNotch)
    let column = shown.clicks(down: 30), heights = [count, 9, 3, 12].map { max(CGFloat(29 + 15 * $0), 44) }
    let answers = column.dropLast()
    #expect(shown.size.height <= 560 && shown.size.height > 480 && column.last?.action == press("open"))
    #expect(answers.map(\.action) == answers.indices.map { press("\($0)") } && answers.count >= 2)
    for (index, answer) in answers.enumerated() {
      let isLast = index == answers.count - 1
      #expect(isLast ? (30...heights[index] - 11).contains(CGFloat(answer.points)) : abs(CGFloat(answer.points) - heights[index]) <= 2)
    }
    #expect(shown.scrollToTheEnd())
    #expect(shown.clicks(down: 30).map(\.action).suffix(2) == [press("3"), press("open")])
  }

  /// A card with a question is higher than others, but never than the display, nor than a card is with anything else.
  @Test
  func theDisplayHasTheLastWord() {
    func height(_ card: NotchCard, _ display: CGFloat) -> CGFloat {
      let visible = CGRect(x: 0, y: 0, width: 1024, height: display)
      return content(card).size(at: .menuBar(icon: CGRect(x: 500, y: display, width: 22, height: 24), visibleFrame: visible)).height
    }
    let long = question(lines(8), [lines(20), lines(20)])
    #expect((530...560).contains(height(long, 900)) && (450...486).contains(height(long, 500)))
    #expect(height(permission(Array(repeating: "a", count: 90)), 900) <= 380 && height(chats(20), 900) <= 380)
  }

  /// The options of a question, with the way to the chat and the limits below, all of them in sight.
  @Test
  func fourOptionsFit() {
    var card = card([.open])
    card.rows = (0...3).map { .init(id: "\($0)", title: "A file", detail: "Easy to read and to copy to another Mac") }
    card.text = nil
    let shown = Shown(content(card), at: highNotch)
    #expect(shown.size.height <= 380 && !shown.scrollToTheEnd())
    let column = shown.clicks(down: 30)
    #expect(column.map(\.action) == ["0", "1", "2", "3", "open"].map(press))
    #expect(column.map(\.points) == Array(repeating: 44, count: 5))
    // Here `open` is no answer: a bare word at the left.
    #expect(shown.click(400, shown.size.height - 50) == nil)
  }

  // MARK: Several answers

  /// Every row is the button of its tick from edge to edge, and no higher for it. The white one below them has its place from
  /// the first moment, and takes a click once there is a tick.
  @Test
  func theWholeRowIsTheTick() {
    var card = question("Which?", ["a", "b", "c"])
    card.buttons = [.open, .write, .yes]
    let plain = content(card).size(at: place)
    card.takesSeveral = true
    let (none, one) = (Shown(content(card, isRead: false), at: place), Shown(content(card, ticks: ["1"]), at: place))
    #expect(none.size == plain && one.size == plain)
    let column = none.clicks(down: 30)
    #expect(column.map(\.action) == ["0", "1", "2", "open"].map(press))
    #expect(column.map(\.points) == [44, 44, 44, 44])
    #expect(none.clicks(across: 32 + 40 + 44 + 8 + 21).map(\.points) == [440])
    #expect(none.clicks(across: plain.height - 65).map(\.action) == ["open", "write"].map(press))
    #expect(one.clicks(across: plain.height - 65).map(\.action) == ["open", "write", "yes"].map(press))
  }

  // MARK: Samples

  /// Rows with a sample of so many lines each.
  func samples(_ lines: Int..., detail: String = "a", line: String = "+--+") -> NotchCard {
    var card = question("Which?", lines.map { _ in detail })
    for (row, count) in lines.enumerated() { card.rows[row].sample = Array(repeating: line, count: count) }
    return card
  }

  /// As high as the longest of them, up to ten lines, whichever row it belongs to.
  @Test
  func theFrameHasRoomForTheLongestSample() {
    func height(_ card: NotchCard) -> CGFloat { content(card).size(at: place).height }
    let line = height(samples(6, 0)) - height(samples(5, 0))
    #expect(line > 10 && height(samples(1, 0)) == height(samples(0, 0)) + 6 + 14 + line)
    #expect(height(samples(0, 5)) == height(samples(5, 3)))
    #expect(height(samples(10, 1)) == height(samples(9, 1)) + line && height(samples(60, 1)) == height(samples(10, 1)))
  }

  /// Where the card has less room the frame gives way first, by whole lines, down to three. Only then the rows scroll.
  @Test(arguments: [1, 3, 4, 12])
  func theRowsComeBeforeTheFrame(lines count: Int) throws {
    let shown = Shown(content(samples(60, 1, 1, detail: lines(count))), at: highNotch)
    let column = shown.clicks(down: 30).map(\.action), scrolls = shown.scrolls.map(\.frame.height)
    let room = (try #require(scrolls.last) - 14) / 14
    #expect(shown.size.height <= 560 && column.first == press("0") && column.last == press("open"))
    #expect(room == room.rounded() && (count == 1 ? room == 10 : room < 10 && shown.size.height > 560 - 14), "\(scrolls)")
    if count == 12 {
      #expect(room == 3 && scrolls.count == 2, "\(scrolls)")
    } else {
      #expect(room > 3 && scrolls.count == 1 && column == ["0", "1", "2", "open"].map(press), "\(scrolls)")
    }
  }

  /// The first one's shows until the pointer comes to another row, also if it moves on there, and stays as it goes on to the
  /// frame.
  @Test(.timeLimit(.minutes(10)))
  func theFrameShowsTheRowThePointerHasComeTo() async throws {
    let shown = Shown(content(samples(2, 30, 4)), at: place)
    /// Of the sample, not of its frame.
    func height() -> CGFloat? {
      shown.panel.contentView?.layoutSubtreeIfNeeded()
      return shown.scrolls.first?.documentView?.frame.height
    }
    let first = try #require(height()), long: CGFloat = 30 * 14 + 14, rows: CGFloat = 32 + 40 + 44 + 8
    var x: CGFloat = 100
    while height() != long {
      x = x == 100 ? 101 : 100
      shown.point(x, rows + 44 + 20)
      try await Task.sleep(for: .milliseconds(10))
    }
    shown.point(100, shown.size.height - 34 - 44 - 30)
    try await Task.sleep(for: .milliseconds(200))
    #expect(height() == long)
    shown.point(100, rows + 20)
    while height() != first { try await Task.sleep(for: .milliseconds(10)) }
  }

  /// On its way to the frame it crosses the rows quickly, but for the first points of the way, and on the one it means it
  /// slows down, however it goes sideways.
  @Test
  func thePointerMeansARowOnceItIsSlowWellInsideIt() {
    let model = CardPanelModel(content: content(samples(1, 1)), place: place)
    let row = CGRect(x: 0, y: 100, width: 440, height: 44)
    func means(_ x: CGFloat, _ y: CGFloat, at time: TimeInterval) -> Bool {
      model.movePointer(to: CGPoint(x: x, y: 32 + y), in: 440, at: time)
      return model.means(row)
    }
    #expect(!means(100, 120, at: 1) && !means(100, 122, at: 1.01))
    #expect(means(100, 122.5, at: 1.02) && means(200, 122.5, at: 1.03))
    // It has only just come over the edge.
    #expect(!means(200, 107, at: 1.5) && !means(200, 107.5, at: 1.51) && means(200, 108, at: 1.52))
    // After a rest the first step says nothing of its speed.
    #expect(!means(200, 114, at: 9))
    model.movePointer(to: nil, in: 440, at: 9.01)
    #expect(!means(200, 120, at: 9.02))
  }

  /// So one sees whose sample that is: its row stays lit, also as the pointer goes on to the frame. Without samples none is.
  @Test(.timeLimit(.minutes(10)))
  func theRowInTheFrameStaysLit() async throws {
    let film = CardFilm(content(samples(2, 30, 4)), at: place)
    /// Beside their words.
    func lit(_ film: CardFilm) -> [Bool] {
      film.run(0.1)
      return [0, 1, 2].map { film.light(in: CGRect(x: 400, y: 124 + 44 * $0 + 20, width: 8, height: 8)) > 0.05 }
    }
    film.comeOut()
    film.run(1)
    #expect(lit(film) == [true, false, false])
    film.model.movePointer(to: CGPoint(x: 100, y: 124 + 44 + 20), in: 440)
    while lit(film) != [false, true, false] { try await Task.sleep(for: .milliseconds(10)) }
    // Over the third one on the way there, without a stop.
    for y in [124 + 2 * 44 + 20, 124 + 3 * 44 + 40] {
      film.model.movePointer(to: CGPoint(x: 100, y: y), in: 440)
      film.run(0.02)
    }
    try await Task.sleep(for: .milliseconds(200))
    #expect(lit(film) == [false, true, false])
    let bare = CardFilm(content(question("Which?", ["a", "b", "c"])), at: place)
    bare.comeOut()
    bare.run(1)
    #expect(lit(bare) == [false, false, false])
  }

  /// Over one that is wider than the frame two fingers sideways move that, and elsewhere they turn the card.
  @Test
  func overAWideSampleTheCardDoesntTurn() {
    for (line, turns) in [(String(repeating: "x", count: 90), false), ("x", true)] {
      let shown = Shown(content(samples(5, 1, line: line), count: 2), at: place)
      #expect(shown.swipe(by: -50, at: shown.size.height - 34 - 44 - 30) == (turns ? .nextPressed : nil))
      #expect(shown.swipe(by: -50, at: 60) == .nextPressed)
    }
  }

  // MARK: A box

  func permission(_ lines: [String]) -> NotchCard {
    var card = card()
    card.box = .init(lines: lines.map { .init(text: $0) })
    return card
  }

  /// However much is asked, the answers and the limits stay in sight, and what has no room scrolls.
  @Test(arguments: [(1, false), (9, false), (10, true), (200, true)])
  func aLongRequestStaysWithin380(lines: Int, scrolls: Bool) {
    let shown = Shown(content(permission((1...lines).map { "line \($0)" })), at: highNotch)
    #expect(shown.size.height <= 380 && shown.scrollToTheEnd() == scrolls)
    #expect(shown.clicks(across: shown.size.height - 65).map(\.action) == ["open", "no", "yes"].map(press))
    #expect(shown.clicks(across: shown.size.height - 30).isEmpty)
  }

  /// A long line goes on in the next ones, never cut, and an empty one keeps its place.
  @Test
  func everyLineStandsWhole() {
    func height(_ lines: String...) -> CGFloat { content(permission(lines)).size(at: place).height }
    let line = height("a", "b") - height("a")
    #expect(line > 10)
    #expect(height("a", "", "b") == height("a") + 2 * line)
    #expect(height(String(repeating: "x", count: 150)) == height("a") + 2 * line)
  }

  /// Above a box the text is a part of what is asked, so it isn't cut either. Anywhere else it ends after three lines.
  /// Without one the box stands as close under the title, and the arrows are as large as anywhere.
  @Test
  func aBoxStandsRightUnderAllOfTheText() {
    func height(_ lines: Int, hasBox: Bool = true) -> CGFloat {
      var card = hasBox ? permission(["git push"]) : card()
      card.text = lines == 0 ? nil : Array(repeating: "Why", count: lines).joined(separator: "\n")
      return content(card).size(at: place).height
    }
    let line = height(3, hasBox: false) - height(2, hasBox: false)
    #expect(line > 10 && height(8) - height(7) == line && height(8, hasBox: false) == height(3, hasBox: false))
    #expect(height(1) - height(0) == 4 + line)
    let shown = Shown(content(permission((1...60).map { "line \($0)" }), count: 2), at: place)
    #expect(shown.clicks(down: 420).first { $0.action == .nextPressed }?.points == 44)
  }

  /// Until all of it was in sight the main answer takes no click; the others do, and nothing moves as it wakes.
  @Test
  func theUnreadAnswerTakesNoClick() {
    let unread = Shown(content(permission(["git push"]), isRead: false), at: place)
    let read = Shown(content(permission(["git push"])), at: place)
    #expect(unread.size == read.size)
    #expect(unread.clicks(across: unread.size.height - 65).map(\.action) == ["open", "no"].map(press))
    #expect(read.clicks(across: read.size.height - 65).map(\.action) == ["open", "no", "yes"].map(press))
  }

  // MARK: Without an answer

  @Test
  func openIsTheWhiteOneWithoutAnAnswer() {
    let alone = CardButtons(card([.open]))
    #expect(alone.main?.id == "open" && alone.open == nil && alone.others.isEmpty)
    let all = CardButtons(card([.open, .yes, .no]))
    #expect(all.main?.id == "yes" && all.open?.id == "open" && all.others.map(\.id) == ["no"])
    // With an answer that isn't the main one too, as on a plan that can only be rejected here; but not under rows.
    let plan = CardButtons(card([.no, .open]))
    #expect(plan.main?.id == "open" && plan.open == nil && plan.others.map(\.id) == ["no"])
    var options = card([.open])
    options.rows = [.init(id: "0", title: "A file")]
    #expect(CardButtons(options).main == nil && CardButtons(options).open?.id == "open")
    // Own words are the white one where nothing is proposed; under rows and beside answers they are a bare word.
    let bare = CardButtons(card([.open, .write]))
    #expect(bare.main?.id == "write" && bare.open?.id == "open" && bare.write == nil)
    let beside = CardButtons(card([.open, .write, .no, .yes]))
    #expect(beside.main?.id == "yes" && beside.write?.id == "write")
    options.buttons.append(.write)
    #expect(CardButtons(options).main == nil && CardButtons(options).write?.id == "write")
  }

  // MARK: Two fingers

  /// One gesture turns the card once, however far it goes; the momentum after it, up and down, and a mouse's wheel don't.
  /// Nor does one that reads down and back up, though it ends beside where it began.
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
    #expect(turns([(.began, -4, -60), (.changed, -14, -60), (.changed, -14, 60), (.changed, -14, 60)]).isEmpty)
    #expect(turns([([], -120, 0), ([], -120, 0)]).isEmpty)
  }

  /// The panel hears the gesture before the views over it: a box that scrolls would keep it to itself.
  @Test(arguments: [60, 200])
  func theGestureTurnsTheCard(height: CGFloat) {
    let shown = Shown(content(permission((1...200).map { "line \($0)" }), index: 2, count: 3), at: place)
    #expect(shown.swipe(by: -50, at: height) == .nextPressed)
    #expect(shown.swipe(by: 50, at: height) == .previousPressed)
    #expect(shown.swipe(by: 50, 200, at: height) == nil)
  }
}

extension NotchCard.Button {
  fileprivate static let yes = Self(id: "yes", title: "Push", kind: .main)
  fileprivate static let no = Self(id: "no", title: "Not yet", kind: .other)
  fileprivate static let open = Self(id: "open", title: "Open chat", kind: .open)
  fileprivate static let write = Self(id: "write", title: "Other…", kind: .write)
}
