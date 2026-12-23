import ComposableArchitecture
import SwiftUI
import Testing
import VortexCore

@testable import VortexShell

// A build without one of them, as any feature can be removed, leaves its test out.
#if canImport(FeatureAgents)
  @testable import FeatureAgents
#endif
#if canImport(FeatureSecrets)
  @testable import FeatureSecrets
#endif

/// A step under its film, which goes where both don't fit (`StepContent`).
extension OnboardingLayoutTests {
  /// The page that connects `features`, some of them `done`, others under way or with a problem.
  func connectPage(
    _ features: [FeatureDescriptor], done: Set<FeatureID> = [], connecting: [FeatureID] = [], problems: [FeatureID: String] = [:]
  ) -> some View {
    @Shared(.onboardingStepsDone) var stepsDone
    $stepsDone.withLock { $0 = done }
    let store = store(.at(.step(features[0].id)), presentation: .flow(.window)) {
      $0.choosable = features
      $0.steps = features.map(\.id)
      $0.connecting = connecting
      $0.connectProblems = problems
    }
    return PageScaffold(store: store, title: Text(verbatim: "Claude Code")) {
      StepContent(film: features[0]) {
        ConnectContent(store: store, companion: features[0].companion!, features: features)
      }
    }.column
  }

  @Test
  func theFilmIsAsWideAsTheWords() {
    let feature = OnboardingFamilyTests.all[0], width = FittingPage<EmptyView>.columnSpace.width
    let film = NSHostingView(rootView: StepContent(film: feature) { EmptyView() }).fittingSize
    #expect(film.width == width && film.height == width * FeaturePreviewView.size.height / FeaturePreviewView.size.width)
  }

  #if canImport(FeatureAgents) && canImport(FeatureSecrets)
    /// Before, meanwhile, after and where one of them fails the page keeps its height: the button stays under the pointer.
    /// In English; Ukrainian is checked on QA snapshots.
    @Test
    func nothingMovesUnderItsFilm() {
      let both = [AgentsModule.descriptor, SecretsModule.descriptor]
      let missing = "Claude Code isn't installed", failed = "Couldn't add Vortex to Claude Code (exit code 143)."
      let before = connectPage(both), height = fullHeight(before)
      expectFits(before, "connect")
      #expect(fullHeight(connectPage(both, connecting: ["agents", "secrets"])) == height)
      #expect(fullHeight(connectPage(both, done: ["agents"], connecting: ["secrets"])) == height)
      #expect(fullHeight(connectPage(both, done: ["agents", "secrets"])) == height)
      #expect(fullHeight(connectPage(both, done: ["agents"], problems: ["secrets": failed])) == height)
      #expect(fullHeight(connectPage(both, problems: ["agents": missing, "secrets": missing])) == height)
      expectFits(connectPage([both[0]], problems: ["agents": missing]), "connect one, without Claude Code")
      expectFits(connectPage([both[1]], done: ["secrets"]), "connect one, done")
    }
  #endif
}
