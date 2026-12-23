#if DEBUG
  import ComposableArchitecture
  import Foundation
  import Testing
  import VortexCore
  import VortexPlatform

  @testable import VortexShell

  /// QA's `onboarding press=…` presses only what the user could: a button that doesn't show is refused.
  @MainActor
  struct OnboardingQATests {
    let windowCalls = CallLog()

    func makeStore(
      progress: OnboardingProgress,
      presentation: OnboardingFeature.Presentation,
      steps: [FeatureID] = [],
      statuses: [Permission: PermissionStatus] = OnboardingNeeds.allOff,
      features: [FeatureDescriptor] = OnboardingNeeds.all
    ) -> StoreOf<ShellFeature> {
      @Shared(.permissionStatuses) var shared
      $shared.withLock { $0 = statuses }
      var state = ShellFeature.State(features: features, onboarding: progress)
      state.onboarding.presentation = presentation
      state.onboarding.steps = steps
      state.onboarding.stepOrder = steps
      return Store(initialState: state) {
        ShellFeature()
      } withDependencies: {
        $0.onboardingProgress.save = { _ in }
        $0.onboardingWindow.present = { [windowCalls] mode, _ in windowCalls.record(mode.rawValue) }
        $0.onboardingWindow.hide = { [windowCalls] _ in windowCalls.record("hide") }
        $0.permissionsClient.setFrequentChecks = { _ in }
        $0.featuresClient.connect = { _ in nil }
        $0.permissionsClient.refresh = {}
        $0.systemClient.relaunch = {}
        $0.continuousClock = TestClock()
        $0.settingsClient.save = { _ in }
        $0.windowClient.setSize = { _ in }
        $0.windowClient.present = { _ in }
        $0.windowClient.setMenuBarIconVisible = { _ in }
      }
    }

    @Test
    func restartIsRefusedWhereNoRestartShows() {
      // An onboarding page with nothing waiting for a relaunch: no "Restart now", no "Restart to check".
      let flow = makeStore(progress: .at(.permission(.accessibility)), presentation: .flow(.window))
      #expect(throws: QAError.self) { try OnboardingQA.press("restart", store: flow) }
      #expect(throws: QAError.self) { try OnboardingQA.press("restartNow", store: flow) }
      // A single page whose permission is simply off: Close only.
      let single = makeStore(
        progress: .finished,
        presentation: .single(.init(permission: .accessibility, kind: .request), .window)
      )
      #expect(throws: QAError.self) { try OnboardingQA.press("restart", store: single) }
      #expect(!single.onboarding.isRelaunching)
    }

    @Test
    func laterIsRefusedUnlessTheGrantWaitsForARelaunch() async throws {
      let single = makeStore(
        progress: .finished,
        presentation: .single(.init(permission: .screenRecording, kind: .request), .window)
      )
      #expect(throws: QAError.self) { try OnboardingQA.press("later", store: single) }
      // Granted for after a relaunch: "Later" shows, and it closes the page.
      let waiting = makeStore(
        progress: .finished,
        presentation: .single(.init(permission: .screenRecording, kind: .request), .window),
        statuses: [.screenRecording: .grantedAfterRestart]
      )
      try OnboardingQA.press("later", store: waiting)
      #expect(waiting.onboarding.presentation == .hidden)
      #expect(await windowCalls.next() == "hide")
    }

    /// On a last page with its permission on, the button reads "Start using Vortex": `start` presses it, and neither
    /// Next nor Skip shows.
    @Test
    func startPressesTheLastPagesButton() throws {
      let last = makeStore(
        progress: .at(.permission(.pasteboard)), presentation: .flow(.window), statuses: OnboardingNeeds.allOn
      )
      #expect(throws: QAError.self) { try OnboardingQA.press("next", store: last) }
      #expect(throws: QAError.self) { try OnboardingQA.press("skip", store: last) }
      try OnboardingQA.press("start", store: last)
      #expect(last.onboarding.progress.completed)
      // Before it, the button is Next.
      let earlier = makeStore(
        progress: .at(.permission(.accessibility)), presentation: .flow(.window), statuses: OnboardingNeeds.allOn
      )
      #expect(throws: QAError.self) { try OnboardingQA.press("start", store: earlier) }
      try OnboardingQA.press("next", store: earlier)
      #expect(earlier.onboarding.page == .permission(.screenRecording))
    }

    /// A step on the last page keeps its Skip, as its text says to skip it; "Start using Vortex" shows once it is done.
    @Test
    func theLastStepIsSkippedUntilItIsDone() throws {
      func lastStep() -> StoreOf<ShellFeature> {
        makeStore(
          progress: .at(.step("secrets")), presentation: .flow(.window), steps: ["secrets"], statuses: OnboardingNeeds.allOn
        )
      }
      let skipped = lastStep()
      #expect(throws: QAError.self) { try OnboardingQA.press("start", store: skipped) }
      try OnboardingQA.press("skip", store: skipped)
      #expect(skipped.onboarding.progress.completed)

      @Shared(.onboardingStepsDone) var done
      $done.withLock { _ = $0.insert("secrets") }
      let connected = lastStep()
      #expect(throws: QAError.self) { try OnboardingQA.press("skip", store: connected) }
      try OnboardingQA.press("start", store: connected)
      #expect(connected.onboarding.progress.completed)
    }

    /// "Connect Claude Code" is pressed only where it shows, once at a time, and not once all is connected.
    @Test
    func connectIsPressedOnlyWhereItShows() throws {
      func makeStore(at page: OnboardingPage) -> StoreOf<ShellFeature> {
        self.makeStore(
          progress: .at(page), presentation: .flow(.window), steps: ["plain", "secrets"], features: OnboardingFamilyTests.all
        )
      }
      for page in [OnboardingPage.basics, .step("plain")] {
        #expect(throws: QAError.self) { try OnboardingQA.press("connect", store: makeStore(at: page)) }
      }
      let store = makeStore(at: .step("secrets"))
      try OnboardingQA.press("connect", store: store)
      #expect(store.onboarding.connecting == ["secrets"])
      #expect(throws: QAError.self) { try OnboardingQA.press("connect", store: store) }
      @Shared(.onboardingStepsDone) var done
      $done.withLock { _ = $0.insert("secrets") }
      #expect(throws: QAError.self) { try OnboardingQA.press("connect", store: makeStore(at: .step("secrets"))) }
    }

    @Test
    func escapeIsRefusedOutsideASinglePage() {
      let flow = makeStore(progress: .at(.basics), presentation: .flow(.window))
      #expect(throws: QAError.self) { try OnboardingQA.press("escape", store: flow) }
    }
  }
#endif
