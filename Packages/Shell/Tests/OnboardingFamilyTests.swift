import ComposableArchitecture
import Foundation
import Testing
import VortexCore

@testable import VortexShell

/// Features that work with the same program (`Companion.app`) share a page, which is on the way only for one that couldn't
/// be connected: one click there connects what isn't yet, one after another, each with its own result.
@MainActor
struct OnboardingFamilyTests {
  let onboarding = OnboardingFeatureTests()
  /// The features asked to connect, in order.
  let asked = CallLog()
  /// What the next ones answer; a feature asked waits for its turn.
  let ends = AsyncStream.makeStream(of: String?.self)

  static func feature(_ id: FeatureID, app: String?) -> FeatureDescriptor {
    var feature = FeatureDescriptor(id: id, title: "Feature", symbol: "star")
    feature.companion = app.map { Companion(app: $0, name: "Claude Code", label: "For Claude") }
    return feature
  }

  /// Two of Claude's with one of another program and a step of nobody's between them.
  static let all = [feature("agents", app: "claude"), feature("editor", app: "editor"), feature("plain", app: nil), feature("secrets", app: "claude")]

  func makeStore(page: FeatureID = "agents", steps: [FeatureID] = ["agents", "secrets"], done: Set<FeatureID> = []) -> TestStoreOf<OnboardingFeature> {
    @Shared(.onboardingStepsDone) var stepsDone
    $stepsDone.withLock { $0 = done }
    let store = onboarding.makeStore(progress: .at(.step(page)), steps: steps, statuses: OnboardingFeatureTests.allSet, choosable: Self.all)
    store.dependencies.featuresClient.connect = { [asked, ends] id in
      asked.record(id)
      for await problem in ends.stream { return problem }
      return nil
    }
    return store
  }

  /// The same with the onboarding open.
  func open(steps: [FeatureID] = ["agents", "secrets"], done: Set<FeatureID> = []) async -> TestStoreOf<OnboardingFeature> {
    let store = makeStore(steps: steps, done: done)
    await store.send(.launched)
    return store
  }

  /// The feature under way ends: connected, as it marks itself, or with a problem.
  func end(_ id: FeatureID, _ problem: String? = nil, in store: TestStoreOf<OnboardingFeature>) async {
    @Shared(.onboardingStepsDone) var stepsDone
    if problem == nil { $stepsDone.withLock { _ = $0.insert(id) } }
    ends.continuation.yield(problem)
    await store.receive(\.connectEnded)
  }

  @Test
  func featuresOfOneProgramShareAPage() {
    func steps(_ steps: FeatureID...) -> [OnboardingPage] {
      makeStore(steps: steps).state.pages.filter { if case .step = $0 { true } else { false } }
    }
    #expect(steps("agents", "editor", "plain", "secrets") == [.step("agents"), .step("editor"), .step("plain")])
    #expect(steps("secrets", "agents") == [.step("secrets")])
    // Only one of them was chosen, or is in this build.
    #expect(steps("editor", "secrets") == [.step("editor"), .step("secrets")])
    let state = makeStore(steps: ["agents", "plain", "secrets"]).state
    #expect(state.family(of: "secrets") == ["agents", "secrets"] && state.family(of: "plain") == ["plain"])
  }

  /// A page saved by a build where each had its own, or before the first of them was added.
  @Test
  func aSavedPageLeadsToItsFamily() {
    #expect(makeStore(page: "secrets").state.page == .step("agents"))
    #expect(makeStore(page: "secrets", steps: ["secrets"]).state.page == .step("secrets"))
    // The first of them has gone since: the page after it in the order, else the last.
    #expect(makeStore(page: "agents", steps: ["editor"]).state.page != .step("agents"))
  }

  /// Connected, or being connected by themselves, they need no page. After a relaunch nobody knows what became of them.
  @Test
  func theirPageIsOnlyForWhatIsntConnected() {
    func isThere(done: Set<FeatureID> = [], connecting: [FeatureID] = [], at page: OnboardingPage = .basics) -> Bool {
      var state = makeStore(done: done).state
      state.progress.page = page.id
      state.connecting = connecting
      return state.pages.contains(.step("agents"))
    }
    #expect(isThere() && isThere(done: ["agents"]) && isThere(connecting: ["secrets"]))
    #expect(!isThere(connecting: ["agents", "secrets"]) && !isThere(done: ["agents"], connecting: ["secrets"]))
    #expect(!isThere(done: ["agents", "secrets"]))
    // It doesn't go from under the pointer.
    #expect(isThere(connecting: ["agents", "secrets"], at: .step("agents")) && isThere(done: ["agents", "secrets"], at: .step("secrets")))
  }

  @Test
  func oneClickConnectsOneAfterAnother() async {
    let store = await open()
    await store.send(.connectTapped)
    #expect(store.state.connecting == ["agents", "secrets"])
    #expect(await asked.next() == "agents")
    // Meanwhile a click does nothing.
    await store.send(.connectTapped)
    #expect(store.state.connecting == ["agents", "secrets"] && store.state.buttons.skipVisible)
    await end("agents", in: store)
    #expect(store.state.connecting == ["secrets"] && store.state.buttons.skipVisible)
    #expect(await asked.next() == "secrets")
    await end("secrets", in: store)
    #expect(store.state.connecting.isEmpty && store.state.connectProblems.isEmpty)
    #expect(store.state.buttons == .init(nextVisible: true, nextEnabled: true, skipVisible: false))
  }

  /// What went wrong stays to be read until the next try is over, and that is only for the one it went wrong with.
  @Test
  func tryAgainLeavesTheConnectedAlone() async {
    let store = await open(), problem = "Exit code 1"
    await store.send(.connectTapped)
    #expect(await asked.next() == "agents")
    await end("agents", in: store)
    #expect(await asked.next() == "secrets")
    await end("secrets", problem, in: store)
    #expect(store.state.connectProblems == ["secrets": problem] && store.state.buttons.skipVisible)
    await store.send(.connectTapped)
    #expect(store.state.connecting == ["secrets"] && store.state.connectProblems == ["secrets": problem])
    #expect(await asked.next() == "secrets")
    await end("secrets", in: store)
    #expect(store.state.connectProblems.isEmpty && !store.state.buttons.skipVisible)
  }

  /// Connected long ago: nothing of it is touched.
  @Test
  func whatIsConnectedIsntConnectedAnew() async {
    let store = await open(done: ["secrets"])
    await store.send(.connectTapped)
    #expect(store.state.connecting == ["agents"])
    #expect(await asked.next() == "agents")
    await end("agents", in: store)
    #expect(store.state.connecting.isEmpty && !store.state.buttons.skipVisible)
  }

  @Test
  func skippingStopsNothing() async {
    let store = await open(steps: ["agents", "plain", "secrets"])
    await store.send(.connectTapped)
    #expect(await asked.next() == "agents")
    await onboarding.go(store, .skipTapped)
    #expect(store.state.page == .step("plain"))
    // There is nothing to connect on this page.
    await end("agents", in: store)
    #expect(await asked.next() == "secrets")
    await end("secrets", in: store)
    #expect(store.state.connecting.isEmpty && store.state.stepsDone == ["agents", "secrets"])
  }
}
