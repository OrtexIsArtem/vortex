import ComposableArchitecture
import SwiftUI
import VortexCore
import VortexPlatform

/// Entry point the app shell reads; registered in Features/Registry.
@MainActor
public enum SecretsModule: CompanionModule {
  public static let id: FeatureID = SecretsFeature.id
  public static let title = LocalizedStringResource("Keys", bundle: .atURL(Bundle.module.bundleURL))
  public static let symbol = "key.horizontal"
  public static let summary = LocalizedStringResource("Secrets Claude uses by name, never by value", bundle: .atURL(Bundle.module.bundleURL))
  public static let details = LocalizedStringResource("Keep API tokens and database URLs in the keychain. Claude Code runs commands with them through a local MCP server and never sees a value: Vortex puts it in and takes it out of the output.", bundle: .atURL(Bundle.module.bundleURL))
  public static let author = "@OrtexIsArtem"
  public static let keeps: LocalizedStringResource? = LocalizedStringResource("Key names and settings; the values are in your keychain.", bundle: .atURL(Bundle.module.bundleURL))
  public static let eraseNote: LocalizedStringResource? = LocalizedStringResource("Your keys are deleted from the keychain and Claude Code loses access to Vortex.", bundle: .atURL(Bundle.module.bundleURL))
  public static let hasOnboardingStep = true
  /// The files in Resources/Catalog/, which the build copies to the top of the bundle, without the folder.
  public static let preview: FeaturePreview? = FeaturePreview(
    video: Bundle.module.url(forResource: "preview", withExtension: "mov"),
    still: Bundle.module.url(forResource: "still", withExtension: "jpg")
  )
  /// Without `programs`: whoever has Claude Code needn't have keys for it, so it is never checked by itself.
  public static let companion = Companion(
    app: ClaudeFinder.appID,
    name: "Claude Code",
    label: LocalizedStringResource("For Claude", bundle: .atURL(Bundle.module.bundleURL)),
    note: LocalizedStringResource("Open chats join after Claude restarts.", bundle: .atURL(Bundle.module.bundleURL))
  )

  /// One store for the life of the app: Claude reaches the keys while the window is closed.
  static let store = Store(initialState: SecretsFeature.State()) {
    SecretsFeature()
  }

  public static func makeTab() -> AnyView {
    AnyView(SecretsView(store: store))
  }

  public static func makeSettings() -> AnyView? {
    AnyView(SecretsSettingsView(store: store))
  }

  /// Keys in Claude Code: done once Connect worked or Claude Code connected.
  public static func makeOnboardingStep() -> OnboardingStep? {
    OnboardingStep(id: id, title: title, view: ClaudeCodeStepView(store: store))
  }

  public static func connect() async -> String? { await store.connect() }

  /// Erase Data: every key's value and the MCP token leave the keychain, and Claude Code forgets the server. The shell
  /// erases the table, the settings file and the folder itself.
  public static func eraseData() async {
    await SecretsFeature.eraseOutsideTheDataFolder()
  }

  public static func setEnabled(_ isEnabled: Bool) {
    #if DEBUG
      registerQACommands()
    #endif
    store.send(isEnabled ? .start : .stop)
  }

  #if DEBUG
    private static var isRegistered = false
    /// The Claude Code step shows now: its view appeared and hasn't gone.
    static var isStepShowing = false

    /// QA mode: `keys press=connect|copyCommand|getClaudeCode` presses the Claude Code step's buttons,
    /// refused while the step doesn't show them; `press=allow|deny` answers the first request waiting;
    /// `add=<name> value=<value> [note=<text>]` saves a key as the form does; `claude=<command> [folder=<path>]` is Claude
    /// Code's `run` call as the MCP server hands it over, without the network or the token. The `keys` state section shows
    /// the step, never the token or the command.
    private static func registerQACommands() {
      guard QA.isActive, !isRegistered else { return }
      isRegistered = true
      QA.registerState(section: "keys") { StepState(store.state) }
      QA.register(command: "keys") { arguments in
        let state = store.state
        if let name = arguments["add"] {
          guard let value = arguments["value"], !value.isEmpty else { throw QAError("keys add= needs value=") }
          store.send(.addTapped)
          store.send(.draftChanged(KeyDraft(name: name, value: value, note: arguments["note"] ?? "")))
          store.send(.saveTapped)
          return
        }
        if let command = arguments["claude"] {
          let session = MCPSession(id: "qa-claude-code", client: "Claude Code")
          if state.sessions[session.id] == nil { store.send(.server(.sessionStarted(session))) }
          var call: [String: JSONValue] = ["command": .string(command)]
          if let folder = arguments["folder"] { call["cwd"] = .string(folder) }
          store.send(.server(.call(MCPCall(
            id: UUID(), session: session.id, client: session.client, tool: .run, arguments: .object(call)
          ))))
          return
        }
        let stepPresses: Set<String> = ["connect", "copyCommand", "getClaudeCode"]
        if let press = arguments["press"], stepPresses.contains(press), !isStepShowing {
          throw QAError("the Claude Code step's buttons are on the feature's catalog page, which isn't showing them")
        }
        switch arguments["press"] {
        case "allow", "deny":
          guard let id = state.approvals.first?.id else { throw QAError("no request is waiting for Allow") }
          store.send(arguments["press"] == "allow" ? .approveTapped(id) : .denyTapped(id))
        case "connect":
          // "Connect Claude Code", or "Try again" after a failure.
          guard state.canConnect, !state.isClaudeStepDone else { throw QAError("Connect isn't there or is disabled now") }
          store.send(.connectTapped)
        case "copyCommand":
          guard state.hasConnectFailed else { throw QAError("Copy command shows only after Connect failed") }
          store.send(.copyConnectCommandTapped)
        case "getClaudeCode":
          guard state.connect == .notInstalled else { throw QAError("the link shows only when Claude Code isn't installed") }
          store.send(.getClaudeCodeTapped)
        default:
          throw QAError("keys takes add=, claude=, or press=allow, deny, connect, copyCommand or getClaudeCode")
        }
      }
    }

    /// The Claude Code step as QA's state shows it.
    struct StepState: Encodable {
      var server: String
      var connect: String
      var canConnect: Bool
      var connected: Bool
      var hasConnected: Bool
      var addedToClaudeCode: Bool
      var stepDone: Bool
      /// The port the step names when the server is down (the Keys card's message), or nil while it shows Connect.
      var serverFailurePort: Int?

      init(_ state: SecretsFeature.State) {
        server = switch state.server {
        case .off: "off"
        case .starting: "starting"
        case .listening: "listening"
        case .failed: "failed"
        case .tokenUnavailable: "tokenUnavailable"
        }
        connect = switch state.connect {
        case .idle: "idle"
        case .running: "running"
        case .added: "added"
        case .notInstalled: "notInstalled"
        case let .failed(exitCode): "failed \(exitCode)"
        }
        canConnect = state.canConnect
        connected = state.isConnectedNow
        hasConnected = state.settings.hasConnected
        addedToClaudeCode = state.settings.addedToClaudeCode
        @Shared(.onboardingStepsDone) var done
        stepDone = done.contains(SecretsFeature.id)
        if case let .serverFailure(.listen(port, _)) = state.claudeStepBody { serverFailurePort = port }
      }
    }
  #endif
}
