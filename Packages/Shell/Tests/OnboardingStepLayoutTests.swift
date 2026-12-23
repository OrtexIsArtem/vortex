import ComposableArchitecture
import SwiftUI
import Testing
import VortexCore

@testable import VortexShell

// A build without it, as any feature can be removed, leaves its test out.
#if canImport(FeatureAgents)
  @testable import FeatureAgents
#endif

/// The features' own steps, each under its film, which goes where both don't fit (`StepContent`).
extension OnboardingLayoutTests {
  func expectFits(_ step: some View, underTheFilmOf id: FeatureID) {
    let feature = FeatureDescriptor(id: id, title: "Feature", symbol: "star")
    let page = PageScaffold(store: store(.at(.step(id)), presentation: .flow(.window)), title: Text(verbatim: "Feature")) {
      StepContent(feature: feature, step: OnboardingStep(id: id, title: "Feature", view: step))
    }
    expectFits(page.column, "\(id)")
  }

  #if canImport(FeatureAgents)
    /// Its longest: Claude Code isn't installed, and where to get it.
    @Test
    func agentsStepFitsUnderItsFilmWithoutClaudeCodeToo() {
      var state = AgentsFeature.State()
      state.connection.refusal = .notInstalled
      expectFits(ConnectStepView(store: Store(initialState: state) { AgentsFeature() }), underTheFilmOf: "agents")
    }
  #endif
}
