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
    var connection = Connection()
    /// The person has asked to see how a card looks.
    var isExampleOut = false
    @Shared(.agentsSettings) var settings
    /// What stands at the notch: the feature's own entry is written after every action, and nowhere else.
    @Shared(.notchCards) var cards
    /// Holds the feature exactly while Claude Code is connected: otherwise the catalog's page and the onboarding show how.
    @Shared(.onboardingStepsDone) var stepsDone
    @Shared(.leftovers) var leftovers
  }

  enum Action: Equatable {
    /// The feature starts, at launch or as it is added.
    case started
    /// It stops: removed.
    case stopped
    case heard(ChatEvent)
    /// The chats that are open now; nil: `claude` didn't answer.
    case openChatsFound([OpenChat]?)
    /// What the person did with a card or a line.
    case notch(NotchCardAnswer)
    /// Whether the chat took the answer the person gave on this card.
    case answered(card: String, isTaken: Bool)
    /// The line of an error has passed unopened, and whether the chat's app was in front and showed it itself.
    case errorPassed(card: String, isSeen: Bool)
    case connection(ConnectionAction)
    case finishedTasksChosen(AgentsSettings.FinishedTasks)
  }

  /// All that ends with the feature. A command to `claude` doesn't.
  enum CancelID { case running }

  @Dependency(\.activeAppClient) var activeApp
  @Dependency(\.agentsBridge) var bridge
  @Dependency(\.appsClient) var apps
  @Dependency(\.claudeConnection) var claude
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
          .run { send in
            await claude.refresh()
            // It listens before it connects: a chat that starts right after the plugin came is heard.
            let events = bridge.events()
            await send(.connection(.begun))
            for await event in events { await send(.heard(event)) }
          },
          .run { send in
            for await answer in notchCards.answers(Self.id) { await send(.notch(answer)) }
          }
        )
        .cancellable(id: CancelID.running)

      case .stopped:
        state.isRunning = false
        state.chats = []
        state.isExampleOut = false
        return .merge(.cancel(id: CancelID.running), takePluginAway(&state))

      case let .heard(event):
        guard state.isRunning else { return .none }
        guard event.kind != .closed else {
          state.chats.remove(id: event.chat.id)
          return .none
        }
        var chat = state.chats[id: event.chat.id] ?? ChatState(chat: event.chat)
        chat.chat = event.chat
        chat.hear(event.kind, at: now, tells: state.settings.finishedTasks)
        state.chats.updateOrAppend(chat)
        return .none

      case let .openChatsFound(open):
        state.connection.hearing = open.map { .init(heard: $0.count(where: \.isHeard), open: $0.count) }
        return .none

      case let .notch(answer):
        return reduce(answer, &state)

      case let .answered(card, isTaken):
        state.chats[id: Chat.id(ofCard: card)]?.answered(card, isTaken: isTaken)
        return .none

      case let .errorPassed(card, isSeen):
        state.chats[id: Chat.id(ofCard: card)]?.errorPassed(card, isSeen: isSeen)
        return .none

      case let .connection(action):
        return reduce(action, &state)

      case let .finishedTasksChosen(tasks):
        state.$settings.withLock { $0.finishedTasks = tasks }
        return .none
      }
    }
    Reduce { state, _ in
      let entry = state.entry
      if state.cards[Self.id] != entry {
        state.$cards.withLock { $0[Self.id] = entry }
      }
      let isConnected = state.settings.isConnected
      if state.stepsDone.contains(Self.id) != isConnected {
        state.$stepsDone.withLock { $0.formSymmetricDifference([Self.id]) }
      }
      return .none
    }
  }

  // MARK: At the notch

  private func reduce(_ answer: NotchCardAnswer, _ state: inout State) -> Effect<Action> {
    switch answer {
    case .pressed(card: State.exampleCard, _), .ended(card: State.exampleCard):
      state.isExampleOut = false
      return .none

    case let .pressed(card, button):
      return press(button, on: card, &state)

    case let .ended(card):
      state.chats[id: Chat.id(ofCard: card)]?.end(card)
      return .none

    case .lineOpened(State.doneLine):
      let done = state.chats.filter { $0.finished != nil }
      guard done.count == 1, let chat = done.first else { return .none }
      return open(chat.chat)

    case .lineEnded(State.doneLine):
      for id in state.chats.ids { state.chats[id: id]?.finished = nil }
      return .none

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

  /// A click on a card that is still at the notch. An answer takes the card back at once; the way to the chat ends one
  /// that was only to be seen, as it does for the shell.
  private func press(_ button: String, on card: String, _ state: inout State) -> Effect<Action> {
    let id = Chat.id(ofCard: card)
    guard let chat = state.chats[id: id], let shown = state.cards[Self.id]?.cards.first(where: { $0.id == card })
    else { return .none }
    guard let index = Int(button), let asked = chat.question else {
      if shown.life == .untilSeen { state.chats[id: id]?.end(card) }
      return open(chat.chat)
    }
    state.chats[id: id]?.question?.stage = .answering
    return .run { send in
      await send(.answered(card: card, isTaken: bridge.answer(id, asked.question.number, index)))
    }
    .cancellable(id: CancelID.running)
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
