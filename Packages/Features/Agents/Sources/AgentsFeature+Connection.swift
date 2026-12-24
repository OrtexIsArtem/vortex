import ComposableArchitecture
import Foundation
import VortexCore

/// Vortex's plugin in Claude Code. It comes as the feature is added, or with a click; it goes as the feature is removed and
/// comes back with it. Taken away inside Claude Code it stays away until the next click: Vortex mends nothing by itself.
extension AgentsFeature {
  struct Connection: Equatable {
    enum Command: Equatable {
      case check, connect, disconnect
    }

    /// The command under way, one at a time.
    var running: Command?
    /// What was wished meanwhile: it comes next, and only the last wish counts.
    var next: Command?
    /// What the last try came to, if it didn't connect.
    var refusal: ClaudeConnection.Outcome?
    /// The bridge can't listen, though the feature runs: nobody hears the chats until the next click.
    var isDeaf = false

    /// Why it isn't connected, as the step says it.
    var failure: ClaudeConnection.Outcome? { refusal ?? (isDeaf ? .failed : nil) }
    /// Under way or next: a click shows at once.
    var isConnecting: Bool { running == .connect || next == .connect }
  }

  @CasePathable
  enum ConnectionAction: Equatable {
    /// The feature has started and listens.
    case begun
    /// The step or the settings show: what they say is asked anew.
    case shown
    /// The bridge listens no more, though the feature runs.
    case listeningEnded
    case connectTapped
    /// A command has ended.
    case checked(Bool?)
    case connected(ClaudeConnection.Outcome)
    case disconnected(Bool)
    /// The way to Claude Code for one who hasn't got it.
    case downloadTapped
    case exampleTapped
  }

  func reduce(_ action: ConnectionAction, _ state: inout State) -> Effect<Action> {
    switch action {
    case .begun:
      // Vortex took it away with the feature, or is just doing so; or the click that had it listen waits for its turn.
      let connects = state.settings.isTakenAway || state.connection.running == .disconnect && state.settings.isConnected
        || state.connection.next == .connect
      return run(connects ? .connect : .check, &state)

    case .shown:
      return state.connection.running == nil ? run(.check, &state) : .none

    case .listeningEnded:
      state.connection.isDeaf = true
      // Nobody tells any more what becomes of them.
      state.chats = []
      return .none

    case .connectTapped:
      let listening = state.connection.isDeaf ? listen(&state) : .none
      state.connection.refusal = nil
      return .merge(listening, run(.connect, &state))

    case let .checked(isConnected):
      if let isConnected { state.$settings.withLock { $0.isConnected = isConnected } }
      return runNext(&state)

    case let .connected(outcome):
      state.connection.refusal = outcome == .connected ? nil : outcome
      if outcome == .connected {
        state.$settings.withLock {
          $0.isConnected = true
          $0.isTakenAway = false
        }
      }
      return runNext(&state)

    case let .disconnected(isDone):
      if isDone {
        state.$settings.withLock {
          // Only what was connected comes back with the feature.
          if $0.isConnected { $0.isTakenAway = true }
          $0.isConnected = false
        }
      } else if !state.isRunning {
        let leftover = Leftover(
          text: String(localized: "Couldn't take the plugin out of Claude Code. Run this in Terminal:", bundle: .module),
          command: ClaudeConnection.removeCommand
        )
        state.$leftovers.withLock { $0[Self.id] = leftover }
      }
      return runNext(&state)

    case .downloadTapped:
      return .run { _ in await files.open(Self.downloadURL) }

    case .exampleTapped:
      state.called = .example
      return .none
    }
  }

  /// It listens before it connects: a chat that starts right after the plugin came is heard.
  func listen(_ state: inout State) -> Effect<Action> {
    state.connection.isDeaf = false
    state.connection.refusal = nil
    return .run { send in
      await claude.refresh()
      let events = bridge.events()
      await send(.connection(.begun))
      for await event in events { await send(.heard(event)) }
      await send(.connection(.listeningEnded))
    }
    .cancellable(id: CancelID.running)
  }

  func run(_ command: Connection.Command, _ state: inout State) -> Effect<Action> {
    guard state.connection.running == nil else {
      // What runs already isn't run twice.
      state.connection.next = command == state.connection.running ? nil : command
      return .none
    }
    state.connection.running = command
    return .run { send in
      switch command {
      case .check: await send(.connection(.checked(claude.isConnected())))
      case .connect: await send(.connection(.connected(claude.connect())))
      case .disconnect: await send(.connection(.disconnected(claude.disconnect())))
      }
    }
  }

  private func runNext(_ state: inout State) -> Effect<Action> {
    let next = state.connection.next
    state.connection.running = nil
    state.connection.next = nil
    if let next { return run(next, &state) }
    return state.isRunning && state.settings.isConnected ? askOpenChats() : .none
  }

  private static let downloadURL = URL(string: "https://claude.com/claude-code")!
}

extension Store where State == AgentsFeature.State, Action == AgentsFeature.Action {
  /// The feature was added, or "Try again" was clicked on the onboarding's page of Claude, see `CompanionModule.connect`.
  func connect() async -> String? {
    send(.connection(.connectTapped))
    for await isConnecting in publisher.map(\.connection.isConnecting).values where !isConnecting { break }
    return state.connection.failure?.line
  }
}

extension ClaudeConnection.Outcome {
  /// Why it isn't connected, and what to do about it where something can be done.
  var line: String? {
    switch self {
    case .connected: nil
    case .notInstalled: String(localized: "Claude Code isn't installed", bundle: .module)
    case .tooOld: String(localized: "Update Claude Code", bundle: .module)
    case .forbidden: String(localized: "Your organization blocks plugins in Claude Code", bundle: .module)
    case .failed: String(localized: "Couldn't connect Claude Code", bundle: .module)
    }
  }
}
