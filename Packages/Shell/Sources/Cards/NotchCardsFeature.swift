import ComposableArchitecture
import Foundation
import VortexCore
import VortexPlatform

/// What features ask and tell at the closed notch (`@Shared(.notchCards)`): when it comes out, how long it stays and what
/// becomes of it. One card holds every request that is out, one of them in sight; the rest wait in the mark. Lines of
/// news pass one at a time, never beside a card.
///
/// The rules are the state's own, apart from effects (CardRules.swift): `take` changes what an action says, then `settle`
/// brings everything in line with the time. The effects here only carry out the difference.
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

    /// What holds it back while it waits, and since when.
    struct Held: Equatable, Sendable {
      var by: Hold
      var since: Duration
    }

    let id: ID
    var card: NotchCard
    let cameAt: Duration
    /// `atTheMac` as it came.
    let cameAtTheMac: Duration
    var phase = Phase.new
    var held: Held?
    /// The mark counts it also while it waits.
    var isMarked = false
    /// The notch hasn't flashed for it, and it was never out.
    var mayFlash = true
    var cameOnceMore = false
    /// The person has called it back from the mark: Hide ends it now, and going by itself counts as put away by hand.
    var isCalled = false
    /// Its box was in sight as it is now, to the end.
    var isBoxRead = false

    /// The rows ticked on a card that takes several, in the card's order.
    var chosen: [String] { card.rows.map(\.id).filter(ticks.contains) }
    var ticks: Set<String> = []

    /// All that it asks was in sight.
    var isRead: Bool { card.box == nil || isBoxRead }
    /// Until then the main answer does nothing: he has seen all of it and, where he may choose several, chosen one.
    var isReady: Bool { isRead && (!card.takesSeveral || !chosen.isEmpty) }

    /// What the person has written for it and not sent: it stays with this request alone, in memory.
    var draft = ""
    var isDraftCopied = false
    /// Its feature took it back while the person was at it, or with words of his on it: it stays, switched off.
    var isTakenBack = false

    /// Words that are nowhere else: only the person ends such a request, by an answer, a copy or Hide.
    var keepsWords: Bool { phase != .over && !isDraftCopied && draft.contains { !$0.isWhitespace } }
    var life: NotchCard.Life { keepsWords ? .untilAnswered : card.life }
    /// Its feature waits for the person's own words.
    var takesWords: Bool { !isTakenBack && card.buttons.contains { $0.kind == .write } }

    mutating func comeOut() {
      phase = .out
      held = nil
      isMarked = true
      mayFlash = false
    }

    /// The person is back after a long break.
    mutating func waitOnceMore() {
      phase = .waiting
      held = nil
      isMarked = true
      cameOnceMore = true
    }

    /// Where it goes as it leaves the card by itself. One the person called for never goes into the mark.
    func phaseOffTheCard(_ phase: Phase) -> Phase {
      card.isCalledFor ? .over : isTakenBack ? .folded : isCalled ? .hidden : phase
    }
  }

  /// The card that is out.
  struct OpenCard: Equatable, Sendable {
    /// The request it came out on: one that takes the place of this card has another.
    let first: Request.ID
    private(set) var inSight: Request.ID
    private(set) var inSightSince: Duration
    /// The person called for the card, or called it back from the mark; it didn't come by itself.
    let isCalled: Bool
    var stay: Stay
    /// The person writes an answer: a line to write in stands in place of the answers, and the panel has the keyboard.
    /// Nothing takes the card away from him by itself.
    private(set) var isWriting = false
    /// The pointer has been on it since what is in sight came, or he has ticked or written something there: he knows how to
    /// hold it.
    var isTouched = false

    /// It came by itself right over a pointer at rest.
    let isOverPointer: Bool
    /// For so long after a request has come into sight it hears no answer: twice as long over a pointer that hasn't moved
    /// since, as he may be clicking again and again at what lies there.
    var deafTime: Duration { isOverPointer && !isTouched && inSight == first ? CardRules.deafTime * 2 : CardRules.deafTime }

    private static let length = Duration.seconds(20)

    init(on id: Request.ID, isCalled: Bool, isOverPointer: Bool = false, at time: Duration) {
      first = id
      inSight = id
      inSightSince = time
      self.isCalled = isCalled
      self.isOverPointer = isOverPointer
      stay = Stay(Self.length, rest: isCalled ? .only(.seconds(3)) : .atLeast(.seconds(3)), at: time)
    }

    mutating func turn(to id: Request.ID, at time: Duration) {
      inSight = id
      isTouched = stay.pointerInsideSince != nil
      write(false, at: time)
    }

    mutating func pointerChanged(isInside: Bool, at time: Duration) {
      stay.pointerChanged(isInside: isInside, at: time)
      if isInside { isTouched = true }
    }

    /// The answers go for the line to write in, or come back: a click may still be meant for what was there.
    mutating func write(_ isWriting: Bool, at time: Duration) {
      self.isWriting = isWriting
      if isWriting { isTouched = true }
      inSightSince = time
      startOver(at: time)
    }

    mutating func startOver(at time: Duration) {
      stay.startOver(Self.length, at: time)
    }

    /// Its feature put another question in the place of the one in sight: a click may still be meant for that one.
    mutating func asksAnew(at time: Duration) { inSightSince = time }
  }

  /// One line of news of one feature.
  struct News: Equatable, Identifiable, Sendable {
    struct ID: Hashable, Sendable {
      var feature: FeatureID
      var line: String
    }

    let id: ID
    let line: NotchLine
    /// `atTheMac` as it came.
    let cameAtTheMac: Duration
    /// It has been, or was too old to: the same words don't come again.
    var isOver = false
  }

  /// The line that is out.
  struct OpenLine: Equatable, Sendable {
    let id: News.ID
    var stay: Stay
  }

  /// What is out at the notch: the panel follows it.
  enum Shown: Equatable, Sendable {
    /// By the request it came out on.
    case card(Request.ID)
    case line(News.ID)
  }

  /// The mark at the notch while requests wait in it.
  struct Mark: Equatable, Sendable {
    /// The owner of its ear, which is no feature.
    static let ear: FeatureID = "requests"

    /// The feature whose request is the oldest in it: the mark takes its place in the ears.
    var owner: FeatureID
    var count: Int
    var isProblem: Bool
    /// Nothing in it has changed for two minutes.
    var isAsleep = false

    /// Of the one who waits with the person.
    var mood: NotchBuddyView.Mood { isProblem ? .worried : isAsleep ? .asleep : .waiting }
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
    /// What features tell, in the order it came.
    var news: IdentifiedArrayOf<News> = []
    /// Never beside a card.
    var openLine: OpenLine?
    /// The request in sight or the pointer has only just come: an answer and Hide do nothing, as the click may be meant
    /// for what was there before.
    var isDeaf = false
    /// The card's time is over, but nobody has touched it, and he may be reading it: the one who waits takes a while to
    /// close it, and the pointer stops him.
    var isClosing = false
    /// When to look at the rules again: the first moment one of them waits for.
    var nextLook: Duration?
    /// Answers the reducer is about to send, and words it is about to copy.
    var answers: [Answer] = []
    var copied: String?
    /// How often the notch has flashed for a request.
    var flashes = 0
    /// What waits in the mark, and since when it has been the same.
    var marked: [Request.ID] = []
    var markedSince: Duration?
    var isMarkAsleep = false

    /// The bundle id of the app in front.
    var frontApp: String?
    /// Vortex's window, a cover over it or the onboarding shows.
    var isVortexOpen = false
    var vortexClosedAt: Duration?
    /// Since when an alarm has been flashing at the notch unseen, and when one last ended.
    var alarmSince: Duration?
    var alarmEndedAt: Duration?
    /// How often the person is read now; nil: not at all.
    var pace: Duration?
    /// The last reading.
    var person = Person()
    /// He has been read since `pace` changed.
    var isPersonRead = false
    /// When he came back to the Mac.
    var backSince: Duration?
    /// The time he has spent at the Mac.
    var atTheMac = Stopwatch(runsSince: .zero)

    @Shared(.notchIndicators) var indicators

    var inSight: NotchCard? { open.flatMap { requests[id: $0.inSight]?.card } }
    /// The pointer is on what is out.
    var isPointerInside: Bool { (open?.stay ?? openLine?.stay)?.pointerInsideSince != nil }
    /// The request in sight needs no answer any more: its buttons are off.
    var isOver: Bool { open.flatMap { requests[id: $0.inSight]?.isTakenBack } ?? false }
    /// The person called for the card that is out: it stays alone.
    var isCalledFor: Bool { inSight?.isCalledFor ?? false }
    var isWriting: Bool { open?.isWriting ?? false }
    /// The place of the request in sight on the card, from 1, and how many there are.
    var position: (index: Int, count: Int)? {
      onCard.firstIndex { $0.id == open?.inSight }.map { ($0 + 1, onCard.count) }
    }

    var line: NotchLine? { openLine.flatMap { news[id: $0.id]?.line } }
    var shown: Shown? { open.map { .card($0.first) } ?? openLine.map { .line($0.id) } }

    /// Nothing is asked and nothing told: what goes on around doesn't matter.
    var isIdle: Bool { requests.isEmpty && news.isEmpty }

    /// None while a card is out.
    var mark: Mark? {
      guard open == nil, let oldest = inMark.first else { return nil }
      return Mark(
        owner: oldest.id.feature, count: inMark.count, isProblem: inMark.contains { $0.card.isProblem }, isAsleep: isMarkAsleep
      )
    }

    var onCard: [Request] { requests.filter { $0.phase == .out } }
    var inMark: [Request] {
      requests.filter {
        !$0.isTakenBack && ($0.phase == .folded || $0.phase == .hidden || $0.phase == .waiting && $0.isMarked)
      }
    }
    /// Lines that wait for their moment.
    var waitingNews: [News] { news.filter { !$0.isOver && $0.id != openLine?.id } }
    /// The one that matters most comes first, then the oldest.
    var nextNews: News? { waitingNews.max { $0.line.priority < $1.line.priority } }

    /// What shows in the ears instead of the entry of the feature that asks: the mark, or nothing while its card is out,
    /// as the card says the same.
    var indicator: NotchIndicator? {
      if let open { return NotchIndicator(leading: [], trailing: [], insteadOf: open.inSight.feature) }
      guard let mark else { return nil }
      return NotchIndicator(
        leading: [.symbol(mark.mood.rawValue)] + (mark.count > 1 ? [.text("\(mark.count)")] : []),
        trailing: [],
        priority: .request,
        word: String(localized: "Waiting", bundle: .module),
        insteadOf: mark.owner
      )
    }
  }

  enum Action: Equatable {
    /// What features ask and tell changed, or which of them have stopped: those lose all of it.
    case cardsChanged([FeatureID: NotchCards], stopped: Set<FeatureID>)
    /// The app in front, by its bundle id.
    case frontAppChanged(String?)
    /// Vortex's window, a cover over it or the onboarding shows, or none of them any more. The shell says so only while
    /// something is asked (`State.isIdle`).
    case vortexOpenChanged(Bool)
    case alarmChanged(isUnseen: Bool)
    case personRead(Person)
    /// The pointer came to what is out, or left it.
    case pointerChanged(isInside: Bool)
    /// A press on a button, or on Hide: each names the request it was drawn for.
    case buttonPressed(Request.ID, button: String)
    /// What the person has written so far.
    case typed(Request.ID, String)
    /// He goes back to the answers, or the keyboard has gone elsewhere: what he has written stays.
    case writingEnded
    /// Takes along what he has written for a request that takes no answer any more.
    case copyPressed(Request.ID)
    case hidePressed(Request.ID)
    /// All of a request's box, or its end, is in sight: this very one.
    case boxRead(Request.ID, NotchCard.Box)
    case previousPressed
    case nextPressed
    /// All that waits in the mark comes back.
    case markPressed
    /// A click on the line that is out.
    case linePressed(News.ID)
    /// `nextLook` has come.
    case timePassed
  }

  private enum CancelID { case person, time }

  @Dependency(\.awakeTime) var awakeTime
  @Dependency(\.cardPanel) var panel
  @Dependency(\.continuousClock) var clock
  @Dependency(\.inputActivityClient) var inputActivity
  @Dependency(\.notchCardClient) var notchCards
  @Dependency(\.pasteboardClient) var pasteboard
  @Dependency(\.windowClient) var window

  var body: some ReducerOf<Self> {
    Reduce { state, action in
      let time = awakeTime()
      let before = state
      state.take(action, at: time)
      state.settle(at: time)
      let (answers, copied) = (state.answers, state.copied)
      (state.answers, state.copied) = ([], nil)
      if before.indicator != state.indicator {
        // Written here, not by an effect, which could land after a newer one's.
        state.$indicators.withLock { [indicator = state.indicator] in $0[Mark.ear] = indicator }
      }
      return .merge(
        send(answers),
        copied.map { text in .run { _ in await pasteboard.copy(.text(text), false, nil) } } ?? .none,
        before.flashes == state.flashes ? .none : .run { _ in await window.flash(.white) },
        before.pace == state.pace ? .none : readPerson(every: state.pace),
        lookAgain(at: state.nextLook)
      )
    }
  }

  private func send(_ answers: [Answer]) -> Effect<Action> {
    guard !answers.isEmpty else { return .none }
    return .run { _ in
      for answer in answers {
        await notchCards.send(answer.answer, answer.feature)
      }
    }
  }

  /// Reads what the person is doing, at once and then at this pace, every second while he is away, and says what changed.
  /// The clock runs on while the Mac sleeps, so he is read as it wakes, before he has touched anything.
  private func readPerson(every pace: Duration?) -> Effect<Action> {
    guard let pace else { return .cancel(id: CancelID.person) }
    return .replacing(CancelID.person) { send in
      var last: Person?
      while !Task.isCancelled {
        let isPointerThere = await panel.isPlaceTaken()
        let person = Person(
          presence: .init(sinceLastInput: inputActivity.sinceLastInput()),
          isTyping: inputActivity.sinceLastKey() < .seconds(1),
          isPointerThere: isPointerThere,
          // One at rest holds nothing back: it stays where he has just answered.
          isPlaceTaken: isPointerThere && inputActivity.sinceLastPointing() < .seconds(1) || inputActivity.isMouseButtonDown()
        )
        if person != last { await send(.personRead(person)) }
        last = person
        try await clock.sleep(for: person.presence == .here ? pace : .seconds(1))
      }
    }
  }

  private func lookAgain(at moment: Duration?) -> Effect<Action> {
    guard let moment else { return .cancel(id: CancelID.time) }
    return .replacing(CancelID.time) { send in
      try await clock.sleep(for: moment - awakeTime())
      await send(.timePassed)
    }
  }
}
