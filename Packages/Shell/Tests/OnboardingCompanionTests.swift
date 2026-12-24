import ComposableArchitecture
import Foundation
import Testing
import VortexCore
import VortexPlatform

@testable import VortexShell

/// The features that work with someone else's program (`FeatureDescriptor.companion`) are a group of the onboarding's
/// Features page, and come checked where its command is, if they name it. Leaving the page connects them to it.
@MainActor
struct OnboardingCompanionTests {
  let onboarding = ShellOnboardingTests()

  nonisolated static let command = URL(fileURLWithPath: "/opt/homebrew/bin/claude")

  static let agents: FeatureDescriptor = {
    var agents = FeatureDescriptor.agents
    agents.companion = Companion(
      app: "com.anthropic.claudefordesktop", name: "Claude Code",
      programs: [URL(fileURLWithPath: "/usr/local/bin/claude"), command], label: "For Claude", note: "Open chats join later."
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
    #expect(store.state.onboarding.companionGroups(isFound: false).map { $0.map(\.id) } == [["agents"]])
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

  // MARK: - Connected by themselves

  static let keys: FeatureDescriptor = {
    var keys = FeatureDescriptor(id: "secrets", title: "Keys", symbol: "key", hasOnboardingStep: true)
    keys.companion = Companion(app: "com.anthropic.claudefordesktop", name: "Claude Code", label: "For Claude")
    return keys
  }()

  /// "start <id>" and "connect <id>", in order.
  let calls = CallLog()

  /// The Features page with these checked. One that can be connected marks its step done; the others say why not.
  func features(chosen: Set<FeatureID>, problems: [FeatureID: String] = [:]) async -> TestStoreOf<ShellFeature> {
    let all = [FeatureDescriptor.home, .timer, Self.agents, Self.keys]
    let store = onboarding.makeStore(
      progress: .at(.features), disabled: all.map(\.id).filter { !chosen.contains($0) }, statuses: nil, features: all,
      stepFeatures: ["agents", "secrets"], featuresChosen: false
    )
    store.dependencies.fileClient.info = { _ in nil }
    store.dependencies.appsClient.isInstalled = { _ in false }
    store.dependencies.featuresClient.setEnabled = { [calls] id, _ in calls.record("start \(id)") }
    store.dependencies.featuresClient.connect = { [calls] id in
      calls.record("connect \(id)")
      @Shared(.onboardingStepsDone) var stepsDone
      if problems[id] == nil { $stepsDone.withLock { _ = $0.insert(id) } }
      return problems[id]
    }
    await onboarding.launch(store, OnboardingNeeds.allOff)
    await store.send(.started)
    return store
  }

  func hasStepPage(_ store: TestStoreOf<ShellFeature>) -> Bool {
    store.state.onboarding.pages.contains { if case .step = $0 { true } else { false } }
  }

  @Test
  func nextConnectsWhatWasChosen() async { await connects(leaving: .nextTapped) }

  @Test
  func closingTheWindowConnectsWhatWasChosen() async { await connects(leaving: .closeTapped) }

  /// One after another, and only once all of them run, while the person goes on: their page isn't on the way.
  private func connects(leaving: OnboardingFeature.Action) async {
    let store = await features(chosen: ["timer", "agents", "secrets"])
    #expect(store.state.onboarding.connects?.name == "Claude Code" && calls.all.isEmpty)
    await store.send(.onboarding(leaving))
    #expect(store.state.onboarding.connecting == ["agents", "secrets"] && !hasStepPage(store))
    await store.receive(\.onboarding.connectEnded)
    #expect(store.state.onboarding.connecting == ["secrets"] && !hasStepPage(store))
    await store.receive(\.onboarding.connectEnded)
    #expect(store.state.onboarding.connecting.isEmpty && !hasStepPage(store))
    #expect(calls.all == ["start timer", "start agents", "start secrets", "connect agents", "connect secrets"])
  }

  @Test
  func whatWasntChosenIsntConnected() async {
    let store = await features(chosen: ["timer"])
    #expect(store.state.onboarding.connects == nil)
    await store.send(.onboarding(.nextTapped))
    #expect(store.state.onboarding.connecting.isEmpty && !hasStepPage(store))
    #expect(await calls.next() == "start timer")
  }

  /// Their page then stands in its place, with the reason and another try.
  @Test
  func oneThatCouldntBeConnectedBringsTheirPage() async {
    let store = await features(chosen: ["agents", "secrets"], problems: ["secrets": "Exit code 1"])
    await store.send(.onboarding(.nextTapped))
    await store.receive(\.onboarding.connectEnded)
    await store.receive(\.onboarding.connectEnded)
    #expect(store.state.onboarding.connectProblems == ["secrets": "Exit code 1"])
    await onboarding.clock.advance(by: .milliseconds(300))
    #expect(store.state.onboarding.nextPage == .step("agents") && !store.state.onboarding.leavingFinishes)
    // Connected at last it stays until he goes on.
    await store.send(.onboarding(.nextTapped))
    store.dependencies.featuresClient.connect = { _ in
      @Shared(.onboardingStepsDone) var stepsDone
      $stepsDone.withLock { _ = $0.insert("secrets") }
      return nil
    }
    await store.send(.onboarding(.connectTapped))
    #expect(store.state.onboarding.connecting == ["secrets"] && store.state.onboarding.page == .step("agents"))
    await store.receive(\.onboarding.connectEnded)
    #expect(store.state.onboarding.page == .step("agents") && store.state.onboarding.buttons.nextVisible)
  }

  /// What was connected on the way is told at the notch once the onboarding is over.
  @Test
  func itsEndTellsWhatIsConnected() async {
    let lines = await linesAtTheEnd(chosen: ["agents", "secrets"])
    #expect(lines.count == 1 && lines.first?.title.contains("Claude Code") == true && lines.first?.text == "Open chats join later.")
  }

  /// "Restart and start" ends it with the next launch, before the features have started and say so.
  @Test
  func anEndByARelaunchTellsItOnceTheyRun() async {
    let store = onboarding.makeStore(progress: .at(.done), statuses: nil, features: [.home, .timer, Self.agents], stepFeatures: ["agents"])
    store.dependencies.fileClient.info = { _ in nil }
    store.dependencies.appsClient.isInstalled = { _ in false }
    @Shared(.onboardingStepsDone) var stepsDone
    @SharedReader(.notchCards) var cards
    await onboarding.launch(store, OnboardingNeeds.allOn)
    #expect(store.state.onboarding.progress.completed && cards.isEmpty)
    $stepsDone.withLock { $0 = ["agents"] }
    await store.send(.started)
    #expect(cards.values.flatMap(\.lines).map(\.id) == ["connected"])
  }

  /// One of them couldn't be: their page has said why, and he went on without it.
  @Test
  func itsEndTellsNothingUnlessAllAreConnected() async {
    #expect(await linesAtTheEnd(chosen: ["agents", "secrets"], problems: ["agents": "Exit code 1"]).isEmpty)
  }

  @Test
  func itsEndTellsNothingElse() async {
    #expect(await linesAtTheEnd(chosen: ["timer"]).isEmpty)
  }

  private func linesAtTheEnd(chosen: Set<FeatureID>, problems: [FeatureID: String] = [:]) async -> [NotchLine] {
    let store = await features(chosen: chosen, problems: problems)
    @SharedReader(.notchCards) var cards
    await store.send(.onboarding(.nextTapped))
    for _ in chosen.subtracting(["timer"]) { await store.receive(\.onboarding.connectEnded) }
    #expect(cards.isEmpty)
    await onboarding.clock.advance(by: .milliseconds(300))
    await store.send(.onboarding(.nextTapped))
    if !problems.isEmpty {
      #expect(store.state.onboarding.page == .step("agents"))
      await onboarding.clock.advance(by: .milliseconds(300))
      await store.send(.onboarding(.skipTapped))
    }
    #expect(store.state.onboarding.progress.completed)
    return cards.values.flatMap(\.lines)
  }

  /// Another program's features stand under its own label, before the others only where this Mac has that one.
  @Test
  func eachProgramHasAGroupOfItsOwn() {
    var editor = FeatureDescriptor(id: "editor", title: "Editor", symbol: "star")
    editor.companion = Companion(app: "com.example.editor", name: "Editor", label: "For Editor")
    var state = OnboardingFeature.State()
    state.choosable = [Self.agents, editor, Self.keys]
    #expect(state.companionGroups(isFound: false).map { $0.map(\.id) } == [["agents", "secrets"], ["editor"]])
    state.companions = ["secrets": .app]
    #expect(state.companionGroups(isFound: true).map { $0.map(\.id) } == [["agents", "secrets"]])
    #expect(state.companionGroups(isFound: false).map { $0.map(\.id) } == [["editor"]])
  }

  /// Under "For Claude" stand both, wherever that group is; whoever has the command needn't have keys for it.
  @Test
  func theyAreAGroupOfTheirOwn() {
    var state = OnboardingFeature.State()
    state.choosable = [.timer, Self.agents, Self.keys, .alerts]
    #expect(state.companionGroups(isFound: false).map { $0.map(\.id) } == [["agents", "secrets"]])
    #expect(state.choosableFeatures.map(\.id) == ["timer", FeatureDescriptor.alerts.id])
    // The country has the first say.
    state.macCountry = FeatureDescriptor.alerts.country
    state.choosable[1].country = FeatureDescriptor.alerts.country
    #expect(state.countryFeatures.map(\.id) == ["agents", FeatureDescriptor.alerts.id] && state.companionGroups(isFound: false).map { $0.map(\.id) } == [["secrets"]])
  }
}
