import ComposableArchitecture
import Foundation
import VortexCore

/// What features ask at the closed notch (`@Shared(.notchCards)`): when a request comes out, how long it stays and what
/// becomes of it. One card holds every request that is out, one of them in sight; the rest wait in the mark.
///
/// The rules are the state's own, apart from effects: `take` changes what an action says, then `settle` brings every
/// request in line with the time. The effects here only carry out the difference.
@Reducer
struct NotchCardsFeature {
  /// One question of one feature.
  struct Request: Equatable, Identifiable, Sendable {
    struct ID: Hashable, Sendable {
      var feature: FeatureID
      var card: String
    }

    enum Phase: String, Sendable {
      /// In its first second, as its own app may have the answer by then.
      case new
      /// For its moment to come out.
      case waiting
      /// On the open card.
      case out
      /// In the mark, gone there by itself.
      case folded
      /// In the mark, put there by hand or meant to start there: only the mark brings it out.
      case hidden
      /// Answered or ended: silent until its feature takes it back.
      case over
    }

    let id: ID
    var card: NotchCard
    let cameAt: Duration
    var phase = Phase.new
  }

  /// The card that is out.
  struct OpenCard: Equatable, Sendable {
    private(set) var inSight: Request.ID
    private(set) var inSightSince: Duration
    /// Its feature took the request in sight back while the pointer was on it: it stays, switched off, until it leaves
    /// sight.
    var isOver = false
    /// The person called the card back from the mark; it didn't come by itself.
    let isCalled: Bool
    private(set) var pointerInsideSince: Duration?
    /// How long the card has been out without the pointer on it, and how long it may be.
    private(set) var time: Stopwatch
    private(set) var stays = Self.fullTime

    private static let fullTime = Duration.seconds(20)
    private static let timeAfterThePointer = Duration.seconds(3)

    init(on id: Request.ID, isCalled: Bool, at time: Duration) {
      inSight = id
      inSightSince = time
      self.isCalled = isCalled
      self.time = Stopwatch(runsSince: time)
    }

    mutating func turn(to id: Request.ID, at time: Duration) {
      inSight = id
      inSightSince = time
      isOver = false
      startOver(at: time)
    }

    mutating func startOver(at time: Duration) {
      self.time = Stopwatch(runsSince: pointerInsideSince == nil ? time : nil)
      stays = Self.fullTime
    }

    mutating func pointerChanged(isInside: Bool, at time: Duration) {
      if isInside {
        pointerInsideSince = time
        self.time.stop(at: time)
      } else {
        pointerInsideSince = nil
        let least = self.time.read(at: time) + Self.timeAfterThePointer
        stays = isCalled ? least : max(stays, least)
        self.time.run(at: time)
      }
    }
  }

  /// The mark at the notch while requests wait in it.
  struct Mark: Equatable, Sendable {
    /// The feature whose request is the oldest in it.
    var owner: FeatureID
    var count: Int
    var isProblem: Bool
  }

  /// What a feature is to hear.
  struct Answer: Equatable, Sendable {
    var feature: FeatureID
    var answer: NotchCardAnswer
  }

  @ObservableState
  struct State: Equatable {
    /// What features ask, in the order it came.
    var requests: IdentifiedArrayOf<Request> = []
    var open: OpenCard?
    /// The request in sight or the pointer has only just come: an answer and Hide do nothing, as the click may be meant
    /// for what was there before.
    var isDeaf = false
    /// When to look at the rules again: the first moment one of them waits for.
    var nextLook: Duration?
    /// Answers the reducer is about to send.
    var answers: [Answer] = []

    var inSight: NotchCard? { open.flatMap { requests[id: $0.inSight]?.card } }
    /// The request in sight needs no answer any more: its buttons are off.
    var isOver: Bool { open?.isOver ?? false }
    /// The place of the request in sight on the card, from 1, and how many there are.
    var position: (index: Int, count: Int)? {
      onCard.firstIndex { $0.id == open?.inSight }.map { ($0 + 1, onCard.count) }
    }

    /// None while a card is out.
    var mark: Mark? {
      guard open == nil, let oldest = inMark.first else { return nil }
      return Mark(owner: oldest.id.feature, count: inMark.count, isProblem: inMark.contains { $0.card.isProblem })
    }

    private var onCard: [Request] { requests.filter { $0.phase == .out } }
    private var inMark: [Request] { requests.filter { $0.phase == .folded || $0.phase == .hidden } }
  }

  enum Action {
    /// From launch on: hears the panel.
    case task
    /// What features ask changed.
    case cardsChanged([FeatureID: NotchCards])
    case panel(CardPanelEvent)
    /// A press on a button, or on Hide: each names the request it was drawn for.
    case buttonPressed(Request.ID, button: String)
    case hidePressed(Request.ID)
    case previousPressed
    case nextPressed
    /// All that waits in the mark comes back.
    case markPressed
    /// `nextLook` has come.
    case timePassed
  }

  private enum CancelID { case panel, time }

  @Dependency(\.cardPanel) var panel
  @Dependency(\.continuousClock) var clock
  @Dependency(\.elapsedTime) var elapsedTime
  @Dependency(\.notchCardClient) var notchCards

  var body: some ReducerOf<Self> {
    Reduce { state, action in
      if case .task = action { return hearPanel() }
      let time = elapsedTime()
      let wasOpen = state.open != nil
      state.take(action, at: time)
      state.settle(at: time)
      let answers = state.answers
      state.answers = []
      return .merge(
        send(answers),
        wasOpen == (state.open != nil) ? .none : show(state.open),
        lookAgain(at: state.nextLook)
      )
    }
  }

  private func hearPanel() -> Effect<Action> {
    .run { send in
      for await event in await panel.events() {
        await send(.panel(event))
      }
    }
    .cancellable(id: CancelID.panel, cancelInFlight: true)
  }

  private func send(_ answers: [Answer]) -> Effect<Action> {
    guard !answers.isEmpty else { return .none }
    return .run { _ in
      for answer in answers {
        await notchCards.send(answer.answer, answer.feature)
      }
    }
  }

  private func show(_ card: OpenCard?) -> Effect<Action> {
    .run { _ in
      if let card { await panel.present(card.isCalled) } else { await panel.dismiss() }
    }
  }

  private func lookAgain(at moment: Duration?) -> Effect<Action> {
    guard let moment else { return .cancel(id: CancelID.time) }
    return .run { send in
      try await clock.sleep(for: moment - elapsedTime())
      await send(.timePassed)
    }
    .cancellable(id: CancelID.time, cancelInFlight: true)
  }
}

// MARK: - The rules

extension NotchCardsFeature.State {
  typealias Request = NotchCardsFeature.Request

  mutating func take(_ action: NotchCardsFeature.Action, at time: Duration) {
    switch action {
    case .task, .timePassed: break
    case let .cardsChanged(features): takeRequests(from: features, at: time)
    case let .panel(.pointerChanged(isInside)): pointerChanged(isInside: isInside, at: time)
    case let .buttonPressed(id, button): press(button, of: id, at: time)
    case let .hidePressed(id): hide(id, at: time)
    case .previousPressed: turn(by: -1, at: time)
    case .nextPressed: turn(by: 1, at: time)
    case .markPressed: callBack(at: time)
    }
  }

  /// Brings every request in line with the rules, until nothing more changes, and notes when to look again.
  mutating func settle(at time: Duration) {
    var look: Look
    var before: Self
    repeat {
      before = self
      look = Look(at: time)
      settle(&look)
    } while self != before
    nextLook = look.next
  }

  private mutating func settle(_ look: inout Look) {
    for request in requests where request.phase == .new && look.hasPassed(.seconds(1), since: request.cameAt) {
      requests[id: request.id]?.phase = request.card.startsInMark ? .hidden : .waiting
    }
    if let open, look.hasPassed(open.stays, on: open.time) { putAway(to: .folded) }
    comeOut(requests.filter { $0.phase == .waiting }.map(\.id), at: look.time)
    isDeaf = !look.hasPassed(.milliseconds(500), since: open?.inSightSince)
      || !look.hasPassed(.milliseconds(300), since: open?.pointerInsideSince)
  }

  // MARK: What features ask

  /// A card under a known id changes in place; one taken back and written again is a new request.
  private mutating func takeRequests(from features: [FeatureID: NotchCards], at time: Duration) {
    let asked = features.sorted { $0.key < $1.key }.flatMap { feature, entry in
      entry.cards.map { (id: Request.ID(feature: feature, card: $0.id), card: $0) }
    }
    for id in requests.ids where !asked.contains(where: { $0.id == id }) {
      if open?.inSight != id {
        requests.remove(id: id)
      } else if open?.pointerInsideSince == nil {
        leaveSight(for: nil, at: time)
      } else {
        // Nothing changes under the pointer by itself: the person may be about to click.
        open?.isOver = true
      }
    }
    for (id, card) in asked {
      if isOver, open?.inSight == id { leaveSight(for: nil, at: time) }
      if requests[id: id] == nil {
        requests.append(Request(id: id, card: card, cameAt: time))
      } else {
        requests[id: id]?.card = card
      }
    }
  }

  // MARK: The open card

  /// Requests join the end of the card that is out, or open one on the first of them, with the folded ones beside it in
  /// the order they came. The hidden stay in the mark.
  private mutating func comeOut(_ ids: [Request.ID], at time: Duration) {
    guard let first = ids.first else { return }
    for id in ids { requests[id: id]?.phase = .out }
    if open == nil {
      for request in requests where request.phase == .folded { requests[id: request.id]?.phase = .out }
      open = .init(on: first, isCalled: false, at: time)
    } else {
      open?.startOver(at: time)
    }
  }

  /// All that waits in the mark comes back, the oldest in sight.
  private mutating func callBack(at time: Duration) {
    guard open == nil, let oldest = inMark.first else { return }
    for request in inMark { requests[id: request.id]?.phase = .out }
    open = .init(on: oldest.id, isCalled: true, at: time)
  }

  /// The card goes, and what is left on it into `phase`; what was called back counts as put away by hand.
  private mutating func putAway(to phase: Request.Phase) {
    guard let open else { return }
    if open.isOver { requests.remove(id: open.inSight) }
    for request in onCard { requests[id: request.id]?.phase = open.isCalled ? .hidden : phase }
    self.open = nil
  }

  /// The request in sight leaves the card for `phase`, or for good with nil or if its feature took it back. The oldest
  /// one left comes into sight; the card goes with the last.
  private mutating func leaveSight(for phase: Request.Phase?, at time: Duration) {
    guard let open else { return }
    if let phase, !open.isOver {
      requests[id: open.inSight]?.phase = phase
    } else {
      requests.remove(id: open.inSight)
    }
    if let oldest = onCard.first {
      self.open?.turn(to: oldest.id, at: time)
    } else {
      self.open = nil
    }
  }

  private mutating func turn(by step: Int, at time: Duration) {
    let ids = onCard.map(\.id)
    guard let open, let index = ids.firstIndex(of: open.inSight), ids.indices.contains(index + step) else { return }
    self.open?.turn(to: ids[index + step], at: time)
    if open.isOver { requests.remove(id: open.inSight) }
  }

  private mutating func pointerChanged(isInside: Bool, at time: Duration) {
    guard let open, isInside != (open.pointerInsideSince != nil) else { return }
    self.open?.pointerChanged(isInside: isInside, at: time)
    if open.isOver { leaveSight(for: nil, at: time) }
  }

  // MARK: What the person presses

  private mutating func press(_ button: String, of id: Request.ID, at time: Duration) {
    guard open?.inSight == id, !isDeaf, !isOver, let card = inSight,
      let button = card.buttons.first(where: { $0.id == button })
    else { return }
    answers.append(.init(feature: id.feature, answer: .pressed(card: id.card, button: button.id)))
    if button.kind == .open {
      requests[id: id]?.phase = card.life == .untilAnswered ? .hidden : .over
      putAway(to: .folded)
    } else {
      leaveSight(for: .over, at: time)
    }
  }

  /// "Later": the request waits in the mark. On a card called back it is the second time, and it is over.
  private mutating func hide(_ id: Request.ID, at time: Duration) {
    guard let open, open.inSight == id, !isDeaf else { return }
    if open.isCalled, !open.isOver { answers.append(.init(feature: id.feature, answer: .ended(card: id.card))) }
    leaveSight(for: open.isCalled ? .over : .hidden, at: time)
  }
}
