import ComposableArchitecture
import Testing
import VortexCore
import VortexPlatform

@testable import FeatureAgents

@MainActor
struct AgentsModuleTests {
  /// A big feature without a tab, in beta, with a setup step. It needs no permission of macOS's lists and goes nowhere on
  /// the internet; only the user adds it, or the onboarding where Claude Code is.
  @Test
  func itHasNoTabAndAsksForNothing() {
    let d = AgentsModule.descriptor
    #expect(d.id == "agents" && d.symbol == "ellipsis.bubble")
    #expect(d.kind == .tabless && !d.hasTab)
    #expect(d.permissionNeeds.isEmpty && d.internetAccess == nil)
    #expect(d.isBeta && d.hasOnboardingStep && !d.isRecommended && !d.isBuiltIn)
    #expect(d.dataFolder == "Agents" && d.keeps != nil && !d.author.isEmpty)
  }

  /// The chats are one click away. A card called for comes out in place of the window, so the shell closes it first.
  @Test
  func itsActionNeedsTheWindowClosedAndHasTheShortcut() {
    let actions = AgentsModule.makeUtilityActions()
    #expect(actions.map(\.id) == ["agents.chats"] && UtilityAction.problems(actions, feature: AgentsModule.id).isEmpty)
    #expect(actions.first?.window == .closed && actions.first?.permission == nil)
    // KeyboardShortcuts takes no dot in a name.
    #expect(actions.first?.shortcut == Hotkey.claudeChats.name && !Hotkey.claudeChats.name.contains("."))
  }

  /// Erase Data takes the plugin out of Claude Code and forgets the shortcut, which only the feature knows about.
  @Test
  func eraseDataTakesThePluginOutAndForgetsTheShortcut() async {
    let erased = LockIsolated<[String]>([])
    await withDependencies {
      $0.hotkeyClient.reset = { hotkey in erased.withValue { $0.append(hotkey.name) } }
      $0.claudeConnection.disconnect = {
        erased.withValue { $0.append("plugin") }
        return true
      }
    } operation: {
      await AgentsModule.eraseData()
    }
    #expect(erased.value == ["claudeChats", "plugin"])
  }
}
