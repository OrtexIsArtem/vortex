import ComposableArchitecture
import SwiftUI
import VortexCore

/// Entry point the app shell reads; registered in Features/Registry. A feature without a tab: it lives at the notch, and
/// its settings page is where Claude Code is connected.
@MainActor
public enum AgentsModule: TablessModule {
  public static let id: FeatureID = AgentsFeature.id
  public static let title = LocalizedStringResource("Agents", bundle: .atURL(Bundle.module.bundleURL))
  public static let symbol = "ellipsis.bubble"
  public static let summary = LocalizedStringResource("Answer Claude Code right from the notch", bundle: .atURL(Bundle.module.bundleURL))
  public static let details = LocalizedStringResource("When Claude stops and waits for you, a card comes out of the notch: one click answers, and the chat goes on. It also says when a long task is done or something went wrong. Works with Claude Code in the Claude app, in a terminal and in VS Code.", bundle: .atURL(Bundle.module.bundleURL))
  public static let author = "@OrtexIsArtem"
  /// Claude Code's mods, which bring the questions, are only months old.
  public static let isBeta = true
  /// Whoever has the command works with Claude Code; many have the app only to talk.
  public static let companion: Companion? = Companion(
    app: Chat.claudeAppID,
    programs: [".local/bin/claude", ".claude/local/claude"].map { URL.homeDirectory.appending(path: $0) }
      + ["/opt/homebrew/bin/claude", "/usr/local/bin/claude"].map { URL(fileURLWithPath: $0) },
    label: LocalizedStringResource("Claude is on this Mac", bundle: .atURL(Bundle.module.bundleURL))
  )
  public static let keeps: LocalizedStringResource? = LocalizedStringResource("Your settings and the plugin's files; nothing your chats say.", bundle: .atURL(Bundle.module.bundleURL))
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

  /// Connecting Claude Code, which its catalog page and the onboarding show until it is done.
  public static func makeOnboardingStep() -> OnboardingStep? {
    OnboardingStep(id: id, title: title, view: ConnectStepView(store: store))
  }

  /// The plugin comes back with the feature and goes with it.
  public static func setEnabled(_ isEnabled: Bool) {
    #if DEBUG
      // A QA run takes commands only on its own channel (VortexPlatform's `QA`): AgentsQA.swift.
      registerQACommands()
    #endif
    store.send(isEnabled ? .started : .stopped)
  }

  /// Erase Data: the plugin leaves Claude Code, if it is still there. The shell erases the settings file and the folder
  /// with the plugin's files itself.
  public static func eraseData() async {
    @Dependency(\.claudeConnection) var connection
    _ = await connection.disconnect()
  }
}
