import Testing
import VortexCore

@testable import FeatureAgents

@MainActor
struct AgentsModuleTests {
  /// It has no tab, needs no permission of macOS's lists and goes nowhere on the internet.
  @Test
  func itHasNoTabAndAsksForNothing() {
    let d = AgentsModule.descriptor
    #expect(d.id == "agents" && d.symbol == "ellipsis.bubble")
    #expect(!d.hasTab)
    #expect(d.permissionNeeds.isEmpty && d.internetAccess == nil)
    #expect(!d.isRecommended && !d.isBuiltIn)
  }
}
