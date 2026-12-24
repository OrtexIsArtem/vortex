import ComposableArchitecture
import SwiftUI
import VortexCore
import VortexPlatform

extension Hotkey {
  /// Claude's chats. None by default; the shell listens for it through the utility action.
  static let claudeChats = Hotkey("claudeChats")
}

/// Entry point the app shell reads; registered in Features/Registry. A feature without a tab: it lives at the notch, and
/// its settings page is where Claude Code is connected.
@MainActor
public enum AgentsModule: TablessModule, CompanionModule {
  public static let id: FeatureID = AgentsFeature.id
  public static let title = LocalizedStringResource("Agents", bundle: .atURL(Bundle.module.bundleURL))
  public static let symbol = "ellipsis.bubble"
  public static let summary = LocalizedStringResource("Answer Claude Code right from the notch", bundle: .atURL(Bundle.module.bundleURL))
  public static let details = LocalizedStringResource("When Claude stops and waits for you, a card comes out of the notch: one click answers, and the chat goes on. It also says when a long task is done or something went wrong. Works with Claude Code in the Claude app, in a terminal and in VS Code.", bundle: .atURL(Bundle.module.bundleURL))
  public static let author = "@OrtexIsArtem"
  /// Claude Code's mods, which bring the questions, are only months old.
  public static let isBeta = true
  /// Whoever has the command works with Claude Code; many have the app only to talk.
  public static let companion = Companion(
    app: ClaudeFinder.appID,
    name: "Claude Code",
    programs: ClaudeFinder.claudeCandidates(path: "", home: URL.homeDirectory),
    label: LocalizedStringResource("For Claude", bundle: .atURL(Bundle.module.bundleURL)),
    note: LocalizedStringResource("Open chats join after Claude restarts.", bundle: .atURL(Bundle.module.bundleURL))
  )
  public static let keeps: LocalizedStringResource? = LocalizedStringResource("Your settings; nothing your chats say.", bundle: .atURL(Bundle.module.bundleURL))
  public static let dataFolder: String? = "Agents"
  public static let hasOnboardingStep = true
  /// The files in Resources/Catalog/, which the build copies to the top of the bundle, without the folder.
  public static let preview: FeaturePreview? = FeaturePreview(
    video: Bundle.module.url(forResource: "preview", withExtension: "mov"),
    still: Bundle.module.url(forResource: "still", withExtension: "jpg")
  )

  /// One store for the life of the app: the chats talk to it, not to a view.
  static let store = Store(initialState: AgentsFeature.State()) {
    AgentsFeature()
  }

  public static func makeSettings() -> AnyView? {
    AnyView(AgentsSettingsView(store: store))
  }

  /// Claude's chats from Home's utilities and by a key: its card comes out in place of the window.
  public static func makeUtilityActions() -> [UtilityAction] {
    let label = LocalizedStringResource("Claude's chats", bundle: .atURL(Bundle.module.bundleURL))
    return [
      UtilityAction(
        id: "\(id).chats", feature: id, symbol: symbol, label: label, help: label, window: .closed,
        shortcut: Hotkey.claudeChats.name
      ) {
        store.send(.chatsTapped)
      },
    ]
  }

  /// Connecting Claude Code: its catalog page shows it until it is done.
  public static func makeOnboardingStep() -> OnboardingStep? {
    OnboardingStep(id: id, title: title, view: ConnectView(store: store))
  }

  public static func connect() async -> String? { await store.connect() }

  /// The plugin goes with the feature, and the shell brings it in again (`connect`).
  public static func setEnabled(_ isEnabled: Bool) {
    #if DEBUG
      // A QA run takes commands only on its own channel (VortexPlatform's `QA`): AgentsQA.swift.
      registerQACommands()
    #endif
    store.send(isEnabled ? .started : .stopped)
  }

  /// Erase Data: the shortcut is forgotten, and the plugin leaves Claude Code, if it is still there. The shell erases the
  /// settings file and the folder with the plugin's files itself.
  public static func eraseData() async {
    @Dependency(\.claudeConnection) var connection
    @Dependency(\.hotkeyClient) var hotkeys
    await hotkeys.reset(.claudeChats)
    _ = await connection.disconnect()
  }
}
