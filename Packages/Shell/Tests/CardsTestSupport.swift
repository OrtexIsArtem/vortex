import ComposableArchitecture
import Foundation
import Testing
import VortexCore

@testable import VortexShell

/// NotchCardsFeature on a clock the test moves; the test stands for its features, its panel and its person.
@MainActor
final class CardsHarness {
  let store: StoreOf<NotchCardsFeature>
  private let clock = ManualClock()
  private let answers = LockIsolated<[FeatureID: [NotchCardAnswer]]>([:])
  private let panel = LockIsolated<[String]>([])
  private let flashed = LockIsolated(0)
  private let said = LockIsolated(0)
  private let onPasteboard = LockIsolated<[String]>([])
  /// How many answers, orders to the panel and flashes the actions so far bring.
  private let due = LockIsolated(0)
  private let doing = LockIsolated(Doing())
  private var asked: [FeatureID: NotchCards] = [:]

  /// What the person does, as macOS would tell it.
  private struct Doing {
    var leftAt: Duration?
    var isTyping = false
    var lastKeyAt: Duration?
    var isPlaceTaken = false
    var isMouseDown = false
    var readings = 0
  }

  init() {
    store = Store(initialState: NotchCardsFeature.State()) { [clock, said, due] in
      // The rules are pure, so this is known before the effects begin.
      Reduce { state, action in
        var next = state
        next.take(action, at: clock.now.offset)
        next.settle(at: clock.now.offset)
        let new = next.answers.count + (next.shown == state.shown ? 0 : 1) + (next.flashes == state.flashes ? 0 : 1)
        due.withValue { $0 += new }
        return .none
      }
      NotchCardsFeature()
      Reduce { _, action in
        if case .personRead = action { said.withValue { $0 += 1 } }
        return .none
      }
    } withDependencies: { [clock, answers, panel, flashed, doing, onPasteboard] in
      $0.continuousClock = clock
      $0.elapsedTime = { clock.now.offset }
      $0.inputActivityClient.sinceLastInput = {
        doing.withValue { $0.readings += 1 }
        return doing.value.leftAt.map { clock.now.offset - $0 } ?? .zero
      }
      $0.inputActivityClient.sinceLastKey = { [doing] in
        doing.value.isTyping ? .zero : doing.value.lastKeyAt.map { clock.now.offset - $0 } ?? .seconds(3600)
      }
      $0.inputActivityClient.isMouseButtonDown = { doing.value.isMouseDown }
      $0.cardPanel.isPlaceTaken = { doing.value.isPlaceTaken }
      $0.windowClient.flash = { _ in flashed.withValue { $0 += 1 } }
      $0.pasteboardClient.copy = { content, _, _ in
        if case let .text(text) = content { onPasteboard.withValue { $0.append(text) } }
      }
      $0.notchCardClient.send = { answer, feature in answers.withValue { $0[feature, default: []].append(answer) } }
      $0.cardPanel.present = { isCalled in panel.withValue { $0.append(isCalled ? "present called" : "present") } }
      $0.cardPanel.dismiss = { panel.withValue { $0.append("dismiss") } }
    }
  }

  var state: NotchCardsFeature.State { store.state }
  var inSight: String? { state.inSight?.id }
  /// The request in sight and how many there are, as the card says it: "1 of 2".
  var position: String? { state.position.map { "\($0.index) of \($0.count)" } }
  /// The line that is out.
  var line: String? { state.line?.id }

  // MARK: The features

  /// A feature writes cards; one under an id it has written before takes that one's place.
  func ask(_ cards: NotchCard..., from feature: FeatureID = "claude") async {
    for card in cards {
      var entry = asked[feature] ?? NotchCards()
      if let index = entry.cards.firstIndex(where: { $0.id == card.id }) {
        entry.cards[index] = card
      } else {
        entry.cards.append(card)
      }
      asked[feature] = entry
    }
    await send(.cardsChanged(asked, stopped: []))
  }

  func takeBack(_ card: String, from feature: FeatureID = "claude") async {
    asked[feature]?.cards.removeAll { $0.id == card }
    await send(.cardsChanged(asked, stopped: []))
  }

  /// The same with lines of news.
  func tell(_ lines: NotchLine..., from feature: FeatureID = "claude") async {
    for line in lines {
      asked[feature, default: NotchCards()].lines.removeAll { $0.id == line.id }
      asked[feature]?.lines.append(line)
    }
    await send(.cardsChanged(asked, stopped: []))
  }

  func takeBackLine(_ line: String, from feature: FeatureID = "claude") async {
    asked[feature]?.lines.removeAll { $0.id == line }
    await send(.cardsChanged(asked, stopped: []))
  }

  /// What was copied, once it is as much as the test expects.
  func copies(_ count: Int) async -> [String] {
    await wait { onPasteboard.value.count >= count }
    return onPasteboard.value
  }

  /// What features heard, once there are as many answers as the test expects: an effect brings each.
  func answers(_ count: Int) async -> [FeatureID: [NotchCardAnswer]] {
    await wait { answers.value.values.joined().count >= count }
    return answers.value
  }

  // MARK: The person

  /// He has gone from the Mac, and is back.
  func leave() { doing.withValue { $0.leftAt = clock.now.offset } }
  func comeBack() { doing.withValue { $0.leftAt = nil } }

  func startTyping() { doing.withValue { $0.isTyping = true } }
  func stopTyping() {
    doing.withValue {
      $0.isTyping = false
      $0.lastKeyAt = clock.now.offset
    }
  }

  var isPlaceTaken: Bool {
    get { doing.value.isPlaceTaken }
    set { doing.withValue { $0.isPlaceTaken = newValue } }
  }
  var isMouseDown: Bool {
    get { doing.value.isMouseDown }
    set { doing.withValue { $0.isMouseDown = newValue } }
  }

  /// How often he has been read, and how often the rules heard of it.
  var readings: Int { doing.value.readings }
  var readingsSaid: Int { said.value }

  /// Presses a button of the request in sight, or of another, as a view that is a moment behind would.
  func press(_ button: String, on card: String? = nil, from feature: FeatureID = "claude") async {
    guard let card = card ?? inSight else { return }
    await send(.buttonPressed(.init(feature: feature, card: card), button: button))
  }

  /// The end of the box in sight shows, or of another, as a view that is a moment behind would say.
  func read(_ card: NotchCard? = nil, from feature: FeatureID = "claude") async {
    guard let card = card ?? state.inSight, let box = card.box else { return }
    await send(.boxRead(.init(feature: feature, card: card.id), box))
  }

  func hide(from feature: FeatureID = "claude") async {
    guard let inSight else { return }
    await send(.hidePressed(.init(feature: feature, card: inSight)))
  }

  /// Clicks a line, also one that has gone, as a view that is a moment behind would.
  func click(_ line: String, from feature: FeatureID = "claude") async {
    await send(.linePressed(.init(feature: feature, line: line)))
  }

  func pointer(isInside: Bool) async {
    await send(.panel(.pointerChanged(isInside: isInside)))
  }

  /// The pointer passes over the card, which folds after its 20 s then, without the one who waits (CardClosingTests).
  func touch() async {
    await pointer(isInside: true)
    await pointer(isInside: false)
  }

  /// What the panel was told, once it was told as much as the test expects.
  func panel(_ count: Int) async -> [String] {
    await wait { panel.value.count >= count }
    return panel.value
  }

  /// How often the notch has flashed; and the same once it has as often as the test expects.
  var flashes: Int { flashed.value }
  func flashes(_ count: Int) async -> Int {
    await wait { flashed.value >= count }
    return flashed.value
  }

  // MARK: Time

  /// Sends actions one right after the other, before any effect of theirs begins.
  func send(_ actions: NotchCardsFeature.Action...) async {
    for action in actions { store.send(action) }
    await settle()
  }

  /// Lets time pass, with a stop at every moment the feature sleeps until.
  func pass(_ duration: Duration) async {
    let end = clock.now.offset + duration
    while let next = clock.deadlines.first, next <= end, !Task.isCancelled {
      clock.move(to: next)
      await settle()
    }
    clock.move(to: end)
  }

  /// Waits until the feature sleeps until the moment its state says, or not at all, has read the person if it reads him,
  /// and has brought all that is due: whatever was under way has happened. Effects keep no order among themselves, so what
  /// one brings could otherwise come after what the next action's does.
  private func settle() async {
    await wait {
      let looks = [state.nextLook].compactMap { $0 }
      let isReading = state.pace != nil
      return clock.deadlines.count == looks.count + (isReading ? 1 : 0)
        && looks.allSatisfy(clock.deadlines.contains) && state.isPersonRead == isReading
        && answers.value.values.joined().count + panel.value.count + flashed.value == due.value
    }
  }

  /// A test past its time limit is cancelled, and nothing else would end the wait.
  private func wait(until condition: () -> Bool) async {
    while !condition() {
      if Task.isCancelled {
        Issue.record(
          "now \(clock.now.offset), sleeps until \(clock.deadlines), next look \(String(describing: state.nextLook)), pace \(String(describing: state.pace)), read \(state.isPersonRead)"
        )
        return
      }
      await Task.yield()
    }
  }
}

/// A clock that moves only when the test moves it, as in Platform's PermissionFeedTests. TestClock's `advance` waits out
/// `Task.megaYield` at every sleep it wakes, and an hour of the cards' rules has hundreds: minutes on a busy machine.
final class ManualClock: Clock, Sendable {
  struct Instant: InstantProtocol {
    var offset: Swift.Duration
    func advanced(by duration: Swift.Duration) -> Self { Self(offset: offset + duration) }
    func duration(to other: Self) -> Swift.Duration { other.offset - offset }
    static func < (lhs: Self, rhs: Self) -> Bool { lhs.offset < rhs.offset }
  }

  private let state = LockIsolated(
    (now: Instant(offset: .zero), sleepers: [UUID: (deadline: Instant, wake: CheckedContinuation<Void, any Error>)]())
  )

  var now: Instant { state.value.now }
  var minimumResolution: Swift.Duration { .zero }
  /// When each sleep under way ends, as time since the clock started, the first one first.
  var deadlines: [Swift.Duration] { state.value.sleepers.values.map(\.deadline.offset).sorted() }

  func sleep(until deadline: Instant, tolerance: Swift.Duration?) async throws {
    let id = UUID()
    try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { wake in
        let isAsleep = state.withValue { state in
          guard !Task.isCancelled, state.now < deadline else { return false }
          state.sleepers[id] = (deadline, wake)
          return true
        }
        if !isAsleep { wake.resume() }
      }
    } onCancel: {
      state.withValue { $0.sleepers.removeValue(forKey: id) }?.wake.resume(throwing: CancellationError())
    }
    try Task.checkCancellation()
  }

  /// Moves the clock on and wakes every sleep that is due.
  func move(to offset: Swift.Duration) {
    let due = state.withValue { state in
      state.now = Instant(offset: offset)
      let now = state.now
      let due = state.sleepers.filter { $0.value.deadline <= now }
      for id in due.keys { state.sleepers[id] = nil }
      return due.values.map(\.wake)
    }
    for wake in due { wake.resume() }
  }
}

extension Duration {
  /// From a card's coming until it has folded, though nobody touches it: its 20 s, and a little more than the one who waits
  /// takes to close it.
  static let untilItFolds = Duration.seconds(24)
}

extension NotchCard {
  /// A question with two answers and the way to its chat.
  static func question(
    _ id: String, title: String = "Push two commits?", text: String? = nil, life: Life = .untilAnswered, app: String? = nil
  ) -> NotchCard {
    NotchCard(
      id: id,
      sender: "Claude",
      title: title,
      text: text,
      buttons: [
        Button(id: "open", title: "Open chat", kind: .open),
        Button(id: "no", title: "Not yet", kind: .other),
        Button(id: "yes", title: "Yes, push", kind: .main),
      ],
      app: app,
      life: life
    )
  }

  /// A permission: all that is asked stands in its box.
  static func permission(_ id: String, _ lines: String..., warning: String? = nil) -> NotchCard {
    NotchCard(
      id: id,
      sender: "Claude",
      title: "Run a command?",
      box: Box(lines: lines.map { .init(text: $0) }, warning: warning),
      buttons: [
        Button(id: "open", title: "Open chat", kind: .open),
        Button(id: "deny", title: "Deny", kind: .other),
        Button(id: "allow", title: "Allow", kind: .main),
      ],
      life: .untilAnswered
    )
  }

  /// What the person calls for: a list, whose first row leads to another card and whose last one leads nowhere.
  static func chats(_ id: String = "chats", opens: String? = nil, app: String? = nil) -> NotchCard {
    NotchCard(
      id: id,
      sender: "Claude",
      title: "Chats",
      rows: [
        Row(id: "a", title: "Fix the login", text: "server", note: "waits 3 min", opens: opens),
        Row(id: "b", title: "Agents", text: "vortex", note: "works 12 min"),
        Row(id: "c", title: "site", note: "done at 14:05", isButton: false),
      ],
      app: app,
      isCalledFor: true
    )
  }

  /// Something that went wrong, which only lights the mark.
  static func problem(_ id: String, app: String? = nil) -> NotchCard {
    NotchCard(id: id, sender: "Claude", title: "Claude stopped", app: app, isProblem: true, startsInMark: true)
  }
}

extension NotchLine {
  static func news(
    _ id: String, title: String = "Done", staysFor: Duration = .seconds(3), priority: Int = 0, app: String? = nil
  ) -> NotchLine {
    NotchLine(id: id, title: title, staysFor: staysFor, priority: priority, app: app)
  }
}
