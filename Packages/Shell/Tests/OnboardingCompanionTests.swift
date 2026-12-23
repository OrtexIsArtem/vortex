import ComposableArchitecture
import Foundation
import Testing
import VortexCore
import VortexPlatform

@testable import VortexShell

/// The features that work with someone else's program (`FeatureDescriptor.companion`) are a group of the onboarding's
/// Features page, and come checked where its command is, if they name it.
@MainActor
struct OnboardingCompanionTests {
  let onboarding = ShellOnboardingTests()

  nonisolated static let command = URL(fileURLWithPath: "/opt/homebrew/bin/claude")

  static let agents: FeatureDescriptor = {
    var agents = FeatureDescriptor.agents
    agents.companion = Companion(
      app: "com.anthropic.claudefordesktop", name: "Claude Code",
      programs: [URL(fileURLWithPath: "/usr/local/bin/claude"), command], label: "For Claude"
    )
    return agents
  }()

  /// An onboarding on Welcome: a first run, unless `featuresChosen`; of Timer and Agents only Timer is checked.
  func welcome(hasCommand: Bool, hasApp: Bool, featuresChosen: Bool = false) async -> TestStoreOf<ShellFeature> {
    let store = onboarding.makeStore(
      progress: OnboardingProgress(), disabled: ["agents"], statuses: nil, features: [.home, .timer, Self.agents],
      featuresChosen: featuresChosen
    )
    // What lies at the other places can't be run, as a link that leads nowhere.
    store.dependencies.fileClient.info = { file in
      FileInfo(size: 1, isDirectory: false, isExecutable: hasCommand && file == Self.command)
    }
    store.dependencies.appsClient.isInstalled = { app in hasApp && app == "com.anthropic.claudefordesktop" }
    await onboarding.launch(store, OnboardingNeeds.allOff)
    return store
  }

  @Test
  func theProgramOnThisMacTagsAndTicks() async {
    let store = await welcome(hasCommand: true, hasApp: false)
    await store.receive(\.companionsFound)
    #expect(store.state.onboarding.chosen == ["timer"])
    await store.send(.onboarding(.getStartedTapped))
    #expect(store.state.onboarding.companions == ["agents": .program])
    #expect(store.state.onboarding.chosen == ["timer", "agents"])
    // Nothing of it runs before the page is left.
    #expect(store.state.runningFeatures.map(\.id) == ["home"])
  }

  /// Many only write in the app: there it is offered, not chosen.
  @Test
  func onlyTheAppTagsWithoutTicking() async {
    let store = await welcome(hasCommand: false, hasApp: true)
    await store.receive(\.companionsFound)
    await store.send(.onboarding(.getStartedTapped))
    #expect(store.state.onboarding.companions == ["agents": .app] && store.state.onboarding.chosen == ["timer"])
  }

  @Test
  func neitherLeavesTheRowAsItIs() async {
    let store = await welcome(hasCommand: false, hasApp: false)
    await store.receive(\.companionsFound)
    await store.send(.onboarding(.getStartedTapped))
    #expect(store.state.onboarding.companions.isEmpty && store.state.onboarding.chosen == ["timer"])
    #expect(store.state.onboarding.companionFeatures.map(\.id) == ["agents"])
  }

  /// The person's word holds: whatever is found later, no row he has before him checks itself.
  @Test
  func untickedItStaysUnticked() async {
    let store = await welcome(hasCommand: true, hasApp: true)
    await store.receive(\.companionsFound)
    await store.send(.onboarding(.getStartedTapped))
    await store.send(.onboarding(.featureToggled("agents")))
    await onboarding.clock.advance(by: .milliseconds(300))
    await store.send(.onboarding(.backTapped))
    await onboarding.clock.advance(by: .milliseconds(300))
    await store.send(.onboarding(.getStartedTapped))
    #expect(store.state.onboarding.page == .features && store.state.onboarding.chosen == ["timer"])
    // The look ends only now.
    await store.send(.companionsFound(["agents": .program]))
    #expect(store.state.onboarding.companions == ["agents": .program] && store.state.onboarding.chosen == ["timer"])
  }

  /// Its features run already: checked, one more would start at once, before the person has left the page.
  @Test
  func anUpdateTicksNothing() async {
    let store = await welcome(hasCommand: true, hasApp: true, featuresChosen: true)
    await store.receive(\.companionsFound)
    await store.send(.onboarding(.getStartedTapped))
    #expect(store.state.onboarding.companions == ["agents": .program] && store.state.onboarding.chosen == ["timer"])
  }

  /// With nothing left to choose nobody looks.
  @Test
  func afterTheOnboardingNobodyLooks() async {
    let store = onboarding.makeStore(statuses: nil, features: [.home, .timer, Self.agents])
    let looks = LockIsolated(0)
    store.dependencies.fileClient.info = { _ in
      looks.withValue { $0 += 1 }
      return nil
    }
    await onboarding.launch(store, OnboardingNeeds.allOff)
    #expect(looks.value == 0)
  }

  /// Under "For Claude" stand both, wherever that group is; whoever has the command needn't have keys for it.
  @Test
  func theyAreAGroupOfTheirOwn() {
    var keys = FeatureDescriptor(id: "secrets", title: "Keys", symbol: "key")
    keys.companion = Companion(app: "com.anthropic.claudefordesktop", name: "Claude Code", label: "For Claude")
    var state = OnboardingFeature.State()
    state.choosable = [.timer, Self.agents, keys, .alerts]
    #expect(state.companionFeatures.map(\.id) == ["agents", "secrets"])
    #expect(state.choosableFeatures.map(\.id) == ["timer", FeatureDescriptor.alerts.id])
    // The country has the first say.
    state.macCountry = FeatureDescriptor.alerts.country
    state.choosable[1].country = FeatureDescriptor.alerts.country
    #expect(state.countryFeatures.map(\.id) == ["agents", FeatureDescriptor.alerts.id] && state.companionFeatures.map(\.id) == ["secrets"])
  }
}
