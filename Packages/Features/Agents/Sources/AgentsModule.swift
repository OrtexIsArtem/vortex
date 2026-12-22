import SwiftUI
import VortexCore

/// Entry point the app shell reads. Not registered in Features/Registry yet.
@MainActor
public enum AgentsModule: UtilityModule {
  public static let id: FeatureID = "agents"
  public static let title = LocalizedStringResource("Agents", bundle: .atURL(Bundle.module.bundleURL))
  public static let symbol = "ellipsis.bubble"
  public static let summary = LocalizedStringResource("Answer Claude Code right from the notch", bundle: .atURL(Bundle.module.bundleURL))
  public static let details = LocalizedStringResource("When Claude stops and waits for you, a card comes out of the notch: one click answers, and the chat goes on. It also says when a long task is done or something went wrong. Works with Claude Code in the Claude app, in a terminal and in VS Code.", bundle: .atURL(Bundle.module.bundleURL))
  public static let author = "@OrtexIsArtem"
}
