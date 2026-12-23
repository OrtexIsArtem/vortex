import ComposableArchitecture
import Foundation
import VortexCore
import VortexPlatform

/// Claude Code's chats at the notch: what they ask comes out as a card, and a click goes back to the chat; what they have
/// finished or broken on passes as a line. The feature remembers of each chat only what still matters (`ChatState`); what
/// stands at the notch follows from that (ChatCards.swift), and when it comes out is the shell's to say.
@Reducer
struct AgentsFeature: Sendable {
  static let id: FeatureID = "agents"

  @ObservableState
  struct State: Equatable {
    /// The feature runs: started at launch or as it is added, until it stops.
    var isRunning = false
    /// In the order they were first heard. What they say lives here alone, in memory.
    var chats: IdentifiedArrayOf<ChatState> = []
    /// The chats open on this Mac as `claude` last listed them, also those that don't talk to Vortex; nil: it didn't say.
    var open: [OpenChat]?
    var connection = Connection()
    /// How many cards each chat has had, also one that has closed: it may be resumed under its id, and the shell may still
    /// keep a card of before for the words on it. So no card's id comes twice.
    var cardCounts: [Chat.ID: Int] = [:]
    /// The card the person has called for.
    var called: CalledCard?
    @Shared(.agentsSettings) var settings
    /// What stands at the notch: the feature's own entry is written after every action, and nowhere else.
    @Shared(.notchCards) var cards
    /// The markers of the limits in the notch's ears, written the same way.
    @Shared(.notchIndicators) var indicators
    /// Since when no chat works, as far as Vortex knows; nil while one does.
    var restsSince: Date? = .distantPast
    /// The limit that is used up, of two the one that is back later.
    var usedUp: LimitWindow?
    /// When the person was last told of it.
    var usedUpTold: Date?
    /// Holds the feature exactly while Claude Code is connected: otherwise the catalog's page and the onboarding show how.
    @Shared(.onboardingStepsDone) var stepsDone
    @Shared(.leftovers) var leftovers

    /// The plugin is in Claude Code, and Vortex hears what it tells.
    var isConnected: Bool { settings.isConnected && !connection.isDeaf }
  }

  enum CalledCard: Equatable {
    /// How a question looks.
    case example
    /// Claude's chats.
    case chats
  }

  enum Action: Equatable {
    /// The feature starts, at launch or as it is added.
    case started
    /// It stops: removed.
    case stopped
    case heard(ChatEvent)
    /// The chats that are open now; nil: `claude` didn't answer.
    case openChatsFound([OpenChat]?)
    /// The person calls for his chats, or puts them away.
    case chatsTapped
    /// What the person did with a card or a line.
    case notch(NotchCardAnswer)
    /// Whether the chat took the answer the person gave on this card.
    case answered(card: String, isTaken: Bool)
    /// By now the chat would have gone on with the answer that was given on this card.
    case waitTimedOut(card: String)
    /// The line of an error has passed unopened, and whether the chat's app was in front and showed it itself.
    case errorPassed(card: String, isSeen: Bool)
    /// The moment has come when the notch changes though nothing happens.
    case timePassed
    case connection(ConnectionAction)
    case finishedTasksChosen(AgentsSettings.FinishedTasks)
    case limitSwitched(LimitWindow, Bool)
    case thresholdChosen(LimitWindow, Int)
  }

  enum CancelID {
    /// All that ends with the feature. A command to `claude` doesn't.
    case running
    case time
  }

  @Dependency(\.activeAppClient) var activeApp
  @Dependency(\.agentsBridge) var bridge
  @Dependency(\.appsClient) var apps
  @Dependency(\.awakeTime) var awakeTime
  @Dependency(\.claudeConnection) var claude
  @Dependency(\.continuousClock) var clock
  @Dependency(\.date.now) var now
  @Dependency(\.fileClient) var files
  @Dependency(\.notchCardClient) var notchCards

  var body: some ReducerOf<Self> {
    Reduce { state, action in
      switch action {
      case .started:
        guard !state.isRunning else { return .none }
        state.isRunning = true
        state.$leftovers.withLock { $0[Self.id] = nil }
        return .merge(
          listen(&state),
          .run { send in
            for await answer in notchCards.answers(Self.id) { await send(.notch(answer)) }
          }
          .cancellable(id: CancelID.running)
        )

      case .stopped:
        state.isRunning = false
        state.chats = []
        state.open = nil
        state.called = nil
        state.restsSince = .distantPast
        // Whatever was seen of the plugin last: one that is switched off goes too, and without any the bridge does nothing.
        return .merge(.cancel(id: CancelID.running), run(.disconnect, &state))

      case let .heard(event):
        return state.isRunning ? hear(event, &state) : .none

      case let .openChatsFound(open):
        state.open = open
        var effects: [Effect<Action>] = []
        for found in open ?? [] {
          if state.chats[id: found.chat.id] != nil {
            state.chats[id: found.chat.id]?.putRight(found.status)
          } else if !state.connection.isDeaf, found.isHeard, found.status == .waiting, found.chat.app != nil {
            // It has waited since before Vortex came: it will say no more of that itself.
            effects.append(hear(ChatEvent(chat: found.chat, kind: .waits(.other)), &state))
          }
        }
        return .merge(effects)

      case .chatsTapped:
        guard state.called != .chats else {
          state.called = nil
          return .none
        }
        return callChats(&state)

      case let .notch(answer):
        return reduce(answer, &state)

      case let .answered(card, isTaken):
        state.chats[id: Chat.id(ofCard: card)]?.answered(card, isTaken: isTaken)
        return .none

      case let .waitTimedOut(card):
        state.chats[id: Chat.id(ofCard: card)]?.waitTimedOut(card)
        return .none

      case let .errorPassed(card, isSeen):
        state.chats[id: Chat.id(ofCard: card)]?.errorPassed(card, isSeen: isSeen)
        return .none

      case .timePassed:
        // What stands at the notch is made anew after every action. One that woke early goes back to sleep.
        return .none

      case let .connection(action):
        return reduce(action, &state)

      case let .finishedTasksChosen(tasks):
        state.$settings.withLock { $0.finishedTasks = tasks }
        return .none

      case let .limitSwitched(window, isOn):
        state.$settings.withLock { $0[window].isOn = isOn }
        return .none

      case let .thresholdChosen(window, threshold):
        state.$settings.withLock { $0[window].threshold = threshold }
        return .none
      }
    }
    Reduce { state, _ in
      let moment = moment
      state.followLimits(at: moment.date)
      for chat in state.chats { state.cardCounts[chat.id] = chat.cardCount }
      let entry = state.entry(at: moment)
      if state.cards[Self.id] != entry {
        state.$cards.withLock { $0[Self.id] = entry }
      }
      let markers = state.markers(at: moment.date)
      if state.indicators[Self.id] != markers {
        state.$indicators.withLock { $0[Self.id] = markers }
      }
      if state.stepsDone.contains(Self.id) != state.isConnected {
        state.$stepsDone.withLock { $0.formSymmetricDifference([Self.id]) }
      }
      return lookAgain(at: state.nextChange(after: moment.date))
    }
  }

  private var moment: Moment { Moment(date: now, awake: awakeTime()) }

  private func lookAgain(at moment: Date?) -> Effect<Action> {
    guard let moment else { return .cancel(id: CancelID.time) }
    return .replacing(CancelID.time) { send in
      // Else macOS wakes it up to a minute late.
      try await clock.sleep(for: .seconds(moment.timeIntervalSince(now)), tolerance: .seconds(1))
      await send(.timePassed)
    }
  }

  // MARK: The chats

  private func hear(_ event: ChatEvent, _ state: inout State) -> Effect<Action> {
    guard event.kind != .closed else {
      state.chats.remove(id: event.chat.id)
      state.open?.removeAll { $0.chat.id == event.chat.id }
      return .none
    }
    var chat = state.chats[id: event.chat.id]
      ?? ChatState(chat: event.chat, at: moment, cardCount: state.cardCounts[event.chat.id] ?? 0)
    if case let .measured(measure) = event.kind { state.read(measure, after: chat.measure, at: now) }
    chat.chat = event.chat
    chat.hear(event.kind, at: moment, tells: state.settings.finishedTasks)
    state.chats.updateOrAppend(chat)
    // Nobody will tell when he answers there. In front the app shows the prompt itself: then he has seen it.
    guard !chat.chat.hasMod, let app = chat.chat.app, let wait = chat.wait, wait.stage == .asked else { return .none }
    return .run { send in
      if await activeApp.frontmost() == app { await send(.notch(.ended(card: wait.cards[0]))) }
    }
    .cancellable(id: CancelID.running)
  }

  // MARK: At the notch

  private func reduce(_ answer: NotchCardAnswer, _ state: inout State) -> Effect<Action> {
    switch answer {
    case .pressed(card: State.exampleCard, _), .wrote(card: State.exampleCard, _), .ended(card: State.exampleCard),
      .ended(card: State.chatsCard):
      state.called = nil
      return .none

    case let .pressed(card: State.chatsCard, button: id):
      state.called = nil
      let chat = state.chats[id: id]?.chat ?? state.open?.first { $0.chat.id == id }?.chat
      return chat.map(open) ?? .none

    case let .pressed(card, button):
      return press(button, on: card, &state)

    case let .wrote(card, text):
      return give(Answer(words: text), to: card, &state)

    case let .chose(card, rows, text):
      return give(Answer(options: rows.compactMap { Int($0) }, words: text), to: card, &state)

    case let .ended(card):
      state.chats[id: Chat.id(ofCard: card)]?.end(card)
      return .none

    case .lineOpened(State.doneLine):
      return open(state.chats.filter { $0.finished != nil }, &state)

    case .lineEnded(State.doneLine):
      for id in state.chats.ids { state.chats[id: id]?.finished = nil }
      return .none

    case .lineOpened(State.usedUpLine):
      return open(state.stopped, &state)

    case .lineEnded(State.usedUpLine):
      state.forgetStopped()
      state.usedUpTold = now
      state.tellLimits(at: now)
      return .none

    case .lineEnded(State.limitLine):
      state.tellLimits(at: now)
      return .none

    case .lineOpened(State.limitLine), .earPressed:
      return callChats(&state)

    case let .lineOpened(line):
      let id = Chat.id(ofCard: line)
      guard let chat = state.chats[id: id], chat.failure?.card == line else { return .none }
      state.chats[id: id]?.end(line)
      return open(chat.chat)

    case let .lineEnded(line):
      let app = state.cards[Self.id]?.lines.first { $0.id == line }?.app
      return .run { send in
        let isSeen = if let app { await activeApp.frontmost() == app } else { false }
        await send(.errorPassed(card: line, isSeen: isSeen))
      }
      .cancellable(id: CancelID.running)
    }
  }

  /// A click on a card that is still at the notch. Whether the way to the chat ends it, the shell says.
  private func press(_ button: String, on card: String, _ state: inout State) -> Effect<Action> {
    guard let chat = state.chats[id: Chat.id(ofCard: card)],
          state.cards[Self.id]?.cards.contains(where: { $0.id == card }) == true
    else { return .none }
    switch button {
    case "allow": return decide(.allow, on: card, &state)
    case "deny": return decide(.deny, on: card, &state)
    default: return Int(button).map { give(Answer(options: [$0]), to: card, &state) } ?? open(chat.chat)
    }
  }

  /// An answer to a question takes its card back at once. Those to a request's questions go together, with the last of them.
  private func give(_ answer: Answer, to card: String, _ state: inout State) -> Effect<Action> {
    let id = Chat.id(ofCard: card)
    if let wait = state.chats[id: id]?.wait, let place = wait.cards.firstIndex(of: card) {
      guard wait.request?.questions.isEmpty == false else { return .none }
      state.chats[id: id]?.wait?.answers[place] = answer
      let answers = wait.cards.indices.compactMap { state.chats[id: id]?.wait?.answers[$0] }
      return answers.count == wait.cards.count ? decide(.answers(answers), on: card, &state) : .none
    }
    if let place = state.chats[id: id]?.tasks.firstIndex(where: { $0.card == card }), let task = state.chats[id: id]?.tasks[place],
       let number = task.number, let option = answer.options.first, task.words.indices.contains(option) {
      state.chats[id: id]?.tasks[place].stage = .answering
      return .run { send in
        await send(.answered(card: card, isTaken: bridge.answer(id, number, Answer(words: task.words[option]))))
      }
      .cancellable(id: CancelID.running)
    }
    guard let asked = state.chats[id: id]?.question, asked.card == card else { return .none }
    state.chats[id: id]?.question?.stage = .answering
    state.chats[id: id]?.question?.words = answer.words
    return .run { send in
      await send(.answered(card: card, isTaken: bridge.answer(id, asked.question.number, answer)))
    }
    .cancellable(id: CancelID.running)
  }

  /// It goes to the very request that the card shows.
  private func decide(_ decision: Decision, on card: String, _ state: inout State) -> Effect<Action> {
    let id = Chat.id(ofCard: card)
    guard let wait = state.chats[id: id]?.wait, wait.cards.contains(card), let request = wait.request else { return .none }
    state.chats[id: id]?.wait?.stage = .answering
    return .run { send in
      await bridge.decide(request.number, decision)
      try await clock.sleep(for: .seconds(2))
      await send(.waitTimedOut(card: card))
    }
    .cancellable(id: CancelID.running)
  }

  /// The card is there at once from what the chats have said; `claude` puts it right a moment later.
  private func callChats(_ state: inout State) -> Effect<Action> {
    state.called = .chats
    return askOpenChats()
  }

  func askOpenChats() -> Effect<Action> {
    .run { send in await send(.openChatsFound(bridge.openChats())) }
      .cancellable(id: CancelID.running)
  }

  /// The one chat a line tells of; of several all, on their card.
  private func open(_ chats: IdentifiedArrayOf<ChatState>, _ state: inout State) -> Effect<Action> {
    guard chats.count == 1, let chat = chats.first else { return callChats(&state) }
    return open(chat.chat)
  }

  /// The very chat in the Claude app; anywhere else its app, unless that has quit, and the chat with it.
  private func open(_ chat: Chat) -> Effect<Action> {
    .run { _ in
      switch chat.home {
      case .claudeApp:
        await apps.open(Chat.claudeAppID, URL(string: "claude://resume?session=\(chat.id)"))
      case let .app(app?):
        guard await apps.running().contains(where: { $0.bundleID == app.bundleID }) else { return }
        await apps.open(app.bundleID, nil)
      case .app(nil): break
      }
    }
  }
}
