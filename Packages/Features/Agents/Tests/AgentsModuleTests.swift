import ComposableArchitecture
import Testing
import VortexCore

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

  /// Erase Data takes the plugin out of Claude Code, which only the feature knows about.
  @Test
  func eraseDataTakesThePluginOutOfClaudeCode() async {
    let removals = LockIsolated(0)
    await withDependencies {
      $0.claudeConnection.disconnect = {
        removals.withValue { $0 += 1 }
        return true
      }
    } operation: {
      await AgentsModule.eraseData()
    }
    #expect(removals.value == 1)
  }
}
