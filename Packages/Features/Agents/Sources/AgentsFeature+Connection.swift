import ComposableArchitecture
import Foundation
import VortexCore

/// Vortex's plugin in Claude Code. One click brings it; it goes as the feature is removed and comes back with it. Taken
/// away inside Claude Code it stays away until the next click: Vortex mends nothing by itself.
extension AgentsFeature {
  struct Connection: Equatable {
    enum Command: Equatable {
      case check, connect, disconnect
    }

    struct Hearing: Equatable {
      var heard: Int
      var open: Int
    }

    /// The command under way, one at a time.
    var running: Command?
    /// What was wished meanwhile: it comes next, and only the last wish counts.
    var next: Command?
    /// Why the last click didn't connect.
    var failure: ClaudeConnection.Outcome?
    /// How many of the open chats talk to Vortex; nil as long as `claude` hasn't told.
    var hearing: Hearing?
  }

  @CasePathable
  enum ConnectionAction: Equatable {
    /// The feature has started and listens.
    case begun
    /// The step or the settings show: what they say is asked anew.
    case shown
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
      // Vortex took it away with the feature, or is just doing so.
      let comesBack = state.settings.isTakenAway || state.connection.running == .disconnect
      return run(comesBack ? .connect : .check, &state)

    case .shown:
      return state.connection.running == nil ? run(.check, &state) : .none

    case .connectTapped:
      state.connection.failure = nil
      return run(.connect, &state)

    case let .checked(isConnected):
      if let isConnected { state.$settings.withLock { $0.isConnected = isConnected } }
      return runNext(&state)

    case let .connected(outcome):
      state.connection.failure = outcome == .connected ? nil : outcome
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
          $0.isConnected = false
          $0.isTakenAway = true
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
      state.isExampleOut = true
      return .none
    }
  }

  /// The feature was removed: the plugin goes with it. While a command runs one can't tell yet whether there is any.
  func takePluginAway(_ state: inout State) -> Effect<Action> {
    guard state.settings.isConnected || state.connection.running != nil else { return .none }
    return run(.disconnect, &state)
  }

  private func run(_ command: Connection.Command, _ state: inout State) -> Effect<Action> {
    guard state.connection.running == nil else {
      state.connection.next = command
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
    let isConnected = state.settings.isConnected
    // What was to be taken away may have gone, or never have come.
    if let next, next != .disconnect || isConnected { return run(next, &state) }
    guard state.isRunning, isConnected else { return .none }
    return .run { send in await send(.openChatsFound(bridge.openChats())) }
      .cancellable(id: CancelID.running)
  }

  private static let downloadURL = URL(string: "https://claude.com/claude-code")!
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
