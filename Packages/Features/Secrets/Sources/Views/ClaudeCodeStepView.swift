import ComposableArchitecture
import SwiftUI
import VortexCore

/// Claude Code's connection, on the feature's catalog page until it is made. Keys that are added are connected by themselves,
/// so here is what came of that, all of it above the window's edge: "Connected ✓", or why not, with "Try again". It runs the
/// same command as the tab's card, in the user's login shell. The token never shows: the command reads it from the
/// environment, and only a fixed line with the exit code is shown on a failure.
struct ClaudeCodeStepView: View {
  let store: StoreOf<SecretsFeature>

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      switch store.claudeStepBody {
      case let .serverFailure(failure):
        // The server isn't running: nothing to connect to. The Keys card's text, which names the port and says what to do.
        ServerFailureMessage(failure: failure)
      case .connect:
        if store.isClaudeStepDone {
          connected
        } else {
          connect
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    #if DEBUG
      // QA presses the step's buttons only while it shows.
      .onAppear { SecretsModule.isStepShowing = true }
      .onDisappear { SecretsModule.isStepShowing = false }
    #endif
  }

  private var connected: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text("Connected ✓", bundle: .module)
      if !store.isConnectedNow {
        Text("Open chats join after Claude restarts.", bundle: .module)
          .font(.system(size: 11.5))
          .foregroundStyle(VortexColor.tertiaryText)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
  }

  /// What went wrong, if anything has, and under it the button.
  @ViewBuilder
  private var connect: some View {
    switch store.connect {
    case .idle, .running, .added:
      EmptyView()
    case .notInstalled:
      Text("Claude Code isn't installed", bundle: .module)
      Button {
        store.send(.getClaudeCodeTapped)
      } label: {
        Text(verbatim: "claude.com/claude-code")
      }
      .buttonStyle(.link)
    case let .failed(exitCode):
      Text("Couldn't add Vortex to Claude Code (exit code \(Int(exitCode))).", bundle: .module)
    }
    HStack(spacing: 10) {
      Button {
        store.send(.connectTapped)
      } label: {
        store.hasConnectFailed ? Text("Try again", bundle: .module) : Text("Connect Claude Code", bundle: .module)
      }
      .buttonStyle(.primaryCapsule)
      .disabled(!store.canConnect)
      if store.connect == .running {
        ProgressView().controlSize(.small)
      }
    }
    if store.hasConnectFailed { fallback }
  }

  /// The command to run by hand: copied concealed, as from the tab's card.
  private var fallback: some View {
    HStack(spacing: 10) {
      CopyButton(Text("Copy command", bundle: .module), style: .quietCapsule) {
        store.send(.copyConnectCommandTapped)
      }
      .disabled(store.connectCommand == nil)
      Text("Run it in Terminal", bundle: .module)
        .foregroundStyle(VortexColor.tertiaryText)
    }
  }
}

extension SecretsFeature {
  /// Why the server isn't running.
  enum ServerFailure: Equatable {
    /// It couldn't listen on this port.
    case listen(port: Int, MCPFailure)
    /// The keychain gave no MCP token.
    case token
  }

  /// What the Claude Code step shows under its text: the Keys card's server failure (`ServerFailureMessage`), or
  /// Connect with its result.
  enum ClaudeStepBody: Equatable {
    case serverFailure(ServerFailure)
    case connect
  }
}

extension SecretsFeature.State {
  /// Why the server isn't running, for the Keys card and the Claude Code step alike; nil while it runs or starts.
  var serverFailure: SecretsFeature.ServerFailure? {
    switch server {
    case let .failed(failure): .listen(port: settings.port, failure)
    case .tokenUnavailable: .token
    case .off, .starting, .listening: nil
    }
  }

  var claudeStepBody: SecretsFeature.ClaudeStepBody {
    serverFailure.map { .serverFailure($0) } ?? .connect
  }

  /// "Connect" works only while the server listens, and once at a time.
  var canConnect: Bool {
    guard case .listening = server, token != nil else { return false }
    return connect != .running
  }

  /// The last run has ended without connecting.
  var hasConnectFailed: Bool {
    switch connect {
    case .notInstalled, .failed: true
    case .idle, .running, .added: false
    }
  }

  /// A Claude Code session is live now.
  var isConnectedNow: Bool { !sessions.isEmpty }
}

extension Store where State == SecretsFeature.State, Action == SecretsFeature.Action {
  /// Keys were added, or "Try again" was clicked on the onboarding's page of Claude, see `CompanionModule.connect`. Just
  /// added, the server has only begun to start.
  func connect() async -> String? {
    for await server in publisher.server.values where server != .starting { break }
    send(.connectTapped)
    for await connect in publisher.connect.values where connect != .running { break }
    return switch state.connect {
    case .added: nil
    case .notInstalled: String(localized: "Claude Code isn't installed", bundle: .module)
    case let .failed(exitCode): String(localized: "Couldn't add Vortex to Claude Code (exit code \(Int(exitCode))).", bundle: .module)
    // Nothing has run, as the server doesn't: its page says why.
    case .idle, .running: String(localized: "Claude can't reach the keys", bundle: .module)
    }
  }
}
