import ComposableArchitecture
import Foundation
import VortexCore

@testable import VortexShell

/// NotchCardsFeature on a clock the test moves; the test stands for its features, its panel and its person.
@MainActor
final class CardsHarness {
  let store: StoreOf<NotchCardsFeature>
  private let clock = ManualClock()
  private let answers = LockIsolated<[FeatureID: [NotchCardAnswer]]>([:])
  private let panel = LockIsolated<[String]>([])
  private var asked: [FeatureID: NotchCards] = [:]

  init() {
    store = Store(initialState: NotchCardsFeature.State()) {
      NotchCardsFeature()
    } withDependencies: { [clock, answers, panel] in
      $0.continuousClock = clock
      $0.elapsedTime = { clock.now.offset }
      $0.notchCardClient.send = { answer, feature in answers.withValue { $0[feature, default: []].append(answer) } }
      $0.cardPanel.present = { isCalled in panel.withValue { $0.append(isCalled ? "present called" : "present") } }
      $0.cardPanel.dismiss = { panel.withValue { $0.append("dismiss") } }
    }
  }

  var state: NotchCardsFeature.State { store.withState { $0 } }
  var inSight: String? { state.inSight?.id }
  /// The request in sight and how many there are, as the card says it: "1 of 2".
  var position: String? { state.position.map { "\($0.index) of \($0.count)" } }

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
    await send(.cardsChanged(asked))
  }

  func takeBack(_ card: String, from feature: FeatureID = "claude") async {
    asked[feature]?.cards.removeAll { $0.id == card }
    await send(.cardsChanged(asked))
  }

  /// What features heard, once there are as many answers as the test expects: an effect brings each.
  func answers(_ count: Int) async -> [FeatureID: [NotchCardAnswer]] {
    await wait { answers.value.values.joined().count >= count }
    return answers.value
  }

  // MARK: The person

  /// Presses a button of the request in sight, or of another, as a view that is a moment behind would.
  func press(_ button: String, on card: String? = nil, from feature: FeatureID = "claude") async {
    guard let card = card ?? inSight else { return }
    await send(.buttonPressed(.init(feature: feature, card: card), button: button))
  }

  func hide(from feature: FeatureID = "claude") async {
    guard let inSight else { return }
    await send(.hidePressed(.init(feature: feature, card: inSight)))
  }

  func pointer(isInside: Bool) async {
    await send(.panel(.pointerChanged(isInside: isInside)))
  }

  /// What the panel was told, once it was told as much as the test expects.
  func panel(_ count: Int) async -> [String] {
    await wait { panel.value.count >= count }
    return panel.value
  }

  // MARK: Time

  func send(_ action: NotchCardsFeature.Action) async {
    store.send(action)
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

  /// Waits until the feature sleeps until the moment its state says, or not at all: whatever was under way has happened.
  private func settle() async {
    await wait { clock.deadlines == [state.nextLook].compactMap { $0 } }
  }

  /// A test past its time limit is cancelled, and nothing else would end the wait.
  private func wait(until condition: () -> Bool) async {
    while !condition(), !Task.isCancelled { await Task.yield() }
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

extension NotchCard {
  /// A question with two answers and the way to its chat.
  static func question(_ id: String, text: String? = nil, life: Life = .untilAnswered) -> NotchCard {
    NotchCard(
      id: id,
      sender: "Claude",
      title: "Push two commits?",
      text: text,
      buttons: [
        Button(id: "open", title: "Open chat", kind: .open),
        Button(id: "no", title: "Not yet", kind: .other),
        Button(id: "yes", title: "Yes, push", kind: .main),
      ],
      life: life
    )
  }

  /// Something that went wrong, which only lights the mark.
  static func problem(_ id: String) -> NotchCard {
    NotchCard(id: id, sender: "Claude", title: "Claude stopped", isProblem: true, startsInMark: true)
  }
}
