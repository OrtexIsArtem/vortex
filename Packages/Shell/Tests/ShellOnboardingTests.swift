import ComposableArchitecture
import Foundation
import Testing
import VortexCore
import VortexPlatform

@testable import VortexShell

/// The shell around the onboarding: entry points while blocked, becoming blocked by any route,
/// the notch window giving way to a page, the menu bar icon, the first read and Done's hint. A utility's cover during a
/// revoke: WindowCoverShellTests.
@MainActor
struct ShellOnboardingTests {
  let clock = TestClock()
  /// The notch window: "present:<reason>" and "dismiss".
  let notchWindow = CallLog()
  /// The onboarding window: "window", "window+activate", "panel", "hide".
  let onboardingWindow = CallLog()
  let quits = CallLog()

  func makeStore(
    progress: OnboardingProgress = .finished,
    required: Set<Permission> = [],
    disabled: [FeatureID] = [],
    statuses: [Permission: PermissionStatus]? = OnboardingNeeds.allOff,
    appVersion: AppVersion = Self.thisVersion,
    askedBefore: Set<Permission> = [],
    features: [FeatureDescriptor] = OnboardingNeeds.all + [.shelf],
    stepFeatures: Set<FeatureID> = [],
    featuresChosen: Bool = true,
    locale: Locale = Locale(identifier: ""),
    timeZone: TimeZone = .gmt
  ) -> TestStoreOf<ShellFeature> {
    @Shared(.permissionStatuses) var shared
    $shared.withLock { $0 = statuses ?? [:] }
    var settings = ShellSettings()
    settings.addedFeatures = features.map(\.id).filter { !disabled.contains($0) }
    settings.featuresChosen = featuresChosen
    var state = ShellFeature.State(
      settings: settings,
      features: features,
      onboarding: progress,
      stepFeatures: stepFeatures,
      appVersion: appVersion,
      askedBefore: askedBefore,
      locale: locale,
      timeZone: timeZone
    )
    state.requiredPermissions = required
    state.onboarding.catalog = state.permissionCatalog
    let store = TestStore(initialState: state) {
      ShellFeature()
    } withDependencies: {
      $0.continuousClock = clock
      $0.windowClient.present = { [notchWindow] reason in notchWindow.record("present:\(reason)") }
      $0.windowClient.dismiss = { [notchWindow] in notchWindow.record("dismiss") }
      $0.windowClient.setMenuBarIconVisible = { _ in }
      $0.windowClient.setAcceptsFiles = { _ in }
      $0.windowClient.holdKeyboard = { _ in }
      $0.windowClient.setHiddenIndicatorOwners = { _ in }
      $0.windowClient.setSize = { _ in }
      $0.windowClient.setSidebarColumns = { _ in }
      $0.hotkeyClient.presses = { _ in .finished }
      $0.launchGuard.beginTrial = { _ in }
      $0.settingsClient.save = { _ in }
      $0.featuresClient.setEnabled = { _, _ in }
      $0.onboardingProgress.save = { _ in }
      $0.onboardingWindow.present = { [onboardingWindow] mode, activate in
        onboardingWindow.record(mode.rawValue + (activate ? "+activate" : ""))
      }
      $0.onboardingWindow.hide = { [onboardingWindow] _ in onboardingWindow.record("hide") }
      $0.permissionsClient.refresh = {}
      $0.permissionsClient.setFrequentChecks = { _ in }
      $0.launchAtLoginClient.status = { .disabled }
      $0.launchAtLoginClient.isSetUp = { false }
      $0.hotkeyClient.shortcut = { _ in nil }
      $0.systemClient.quit = { [quits] in quits.record("quit") }
    }
    store.timeout = .seconds(60)
    store.exhaustivity = .off(showSkippedAssertions: false)
    return store
  }

  // MARK: - Blocked

  @Test
  func whileBlockedEveryEntryPointOpensTheBlockingPageAndNeverTheNotchWindow() async {
    let store = makeStore(required: [.accessibility])
    #expect(store.state.isBlocked)
    func entry(_ action: ShellFeature.Action) async {
      await store.send(action)
      await store.receive(\.onboarding.blockedEntry)
      #expect(store.state.onboarding.presentation == .single(.init(permission: .accessibility, kind: .blocked), .window))
      #expect(store.state.openReason == nil)
      #expect(await onboardingWindow.next() == "window+activate")
      await store.send(.onboarding(.closeTapped))
      #expect(await onboardingWindow.next() == "hide")
    }
    await entry(.openHotkeyPressed)
    await entry(.window(.menuBarIconClicked))
    await entry(.menuOpenTapped)
    await entry(.menuSettingsTapped)
    await entry(.featureHotkeyPressed("timer"))
    await entry(.window(.notchClicked(feature: nil)))
    // A file dragged onto the notch too.
    await entry(.window(.fileDragEnteredNotch))
    // A hover shows the page without activating Vortex.
    await store.send(.window(.notchHoverChanged(isInside: true)))
    await clock.advance(by: .milliseconds(300))
    await store.receive(\.hoverDelayElapsed)
    await store.receive(\.onboarding.blockedEntry)
    #expect(store.state.openReason == nil)
    #expect(await onboardingWindow.next() == "window")
    // «Quit Vortex» still works.
    await store.send(.quitButtonTapped)
    #expect(await quits.next() == "quit")
    // The notch window was asked to close each time, never to open.
    #expect(!notchWindow.all.contains { $0.hasPrefix("present") })
  }

  @Test
  func aRevokeWhileTheNotchWindowIsOpenClosesItAndOpensTheBlockingPage() async {
    let store = makeStore(required: [.accessibility], statuses: OnboardingNeeds.allOn)
    #expect(!store.state.isBlocked)
    await store.send(.openHotkeyPressed)
    #expect(store.state.openReason == .hotkey)
    #expect(await notchWindow.next() == "present:hotkey")
    var revoked = OnboardingNeeds.allOn
    revoked[.accessibility] = .notGranted
    await store.send(.permissionStatusesChanged(revoked))
    #expect(store.state.openReason == nil)
    #expect(store.state.appBlocked)
    #expect(await notchWindow.next() == "dismiss")
    await store.receive(\.onboarding.blocked)
    #expect(store.state.onboarding.presentation == .single(.init(permission: .accessibility, kind: .blocked), .window))
    // Granted again: the page closes 1.5 s after ✓, and the notch window opens again.
    await store.send(.permissionStatusesChanged(OnboardingNeeds.allOn))
    #expect(!store.state.appBlocked)
    await clock.advance(by: .milliseconds(1_500))
    await store.receive(\.onboarding.singleCloseElapsed)
    #expect(store.state.onboarding.presentation == .hidden)
    await store.send(.openHotkeyPressed)
    #expect(store.state.openReason == .hotkey)
  }

  /// Turning on a feature that needs a required permission that is off blocks at once: the notch window closes and the
  /// blocking page opens.
  @Test
  func turningOnAFeatureThatNeedsAMissingRequiredPermissionClosesTheWindowAndOpensThePage() async {
    let store = makeStore(required: [.screenRecording], disabled: ["tasks"])
    #expect(!store.state.isBlocked)
    await store.send(.openHotkeyPressed)
    #expect(await notchWindow.next() == "present:hotkey")
    await store.send(.featureAdded("tasks"))
    #expect(store.state.appBlocked)
    #expect(store.state.openReason == nil)
    #expect(await notchWindow.next() == "dismiss")
    await store.receive(\.onboarding.blocked)
    #expect(store.state.onboarding.presentation == .single(.init(permission: .screenRecording, kind: .blocked), .window))
    #expect(await onboardingWindow.next() == "window+activate")
  }

  /// A new required set blocks the same way, and an unfinished onboarding jumps to the page of the missing permission.
  @Test
  func aNewRequiredSetBlocksAndTheOnboardingJumpsToThePage() async {
    let store = makeStore(progress: .at(.basics))
    await store.send(.binding(.set(\.requiredPermissions, [.accessibility])))
    #expect(store.state.appBlocked)
    await store.receive(\.onboarding.blocked)
    #expect(store.state.onboarding.presentation == .flow(.window))
    #expect(store.state.onboarding.page == .permission(.accessibility))
  }

  @Test
  func entryPointsWaitForTheFirstStatusRead() async {
    let store = makeStore(required: [.accessibility], statuses: nil)
    await store.send(.openHotkeyPressed)
    #expect(store.state.openReason == nil)
    #expect(store.state.pendingEntry == .hotkey)
    // The first read says not blocked: the window opens as asked.
    await store.send(.permissionStatusesChanged(OnboardingNeeds.allOn))
    #expect(store.state.openReason == .hotkey)
    #expect(store.state.pendingEntry == nil)

    let blocked = makeStore(required: [.accessibility], statuses: nil)
    await blocked.send(.menuOpenTapped)
    await blocked.send(.permissionStatusesChanged(OnboardingNeeds.allOff))
    await blocked.receive(\.onboarding.launched)
    #expect(blocked.state.openReason == nil)
    #expect(blocked.state.onboarding.presentation == .single(.init(permission: .accessibility, kind: .blocked), .window))
  }

  // MARK: - Pages

  /// «Continue setup» closes the notch window before the onboarding comes forward.
  @Test
  func continueSetupClosesTheNotchWindowFirst() async {
    let store = makeStore(progress: .at(.basics))
    await store.send(.openHotkeyPressed)
    #expect(await notchWindow.next() == "present:hotkey")
    await store.send(.continueSetupTapped)
    #expect(store.state.openReason == nil)
    #expect(await notchWindow.next() == "dismiss")
    await store.receive(\.onboarding.continueSetupTapped)
    #expect(store.state.onboarding.presentation == .flow(.window))
    #expect(await onboardingWindow.next() == "window+activate")

    // Once the onboarding is done, the menu item isn't there, and nothing changes.
    let done = makeStore(progress: .finished)
    await done.send(.openHotkeyPressed)
    await done.send(.continueSetupTapped)
    #expect(done.state.openReason == .hotkey)
  }

  /// A notch window opened before the first read closes when the onboarding window shows then.
  @Test
  func aNotchWindowOpenAtTheFirstReadClosesWhenTheOnboardingShows() async {
    let store = makeStore(progress: .at(.welcome), statuses: nil)
    await store.send(.openHotkeyPressed)
    #expect(store.state.openReason == .hotkey)
    await store.send(.permissionStatusesChanged(OnboardingNeeds.allOff))
    #expect(store.state.openReason == nil)
    await store.receive(\.onboarding.launched)
    #expect(store.state.onboarding.presentation == .flow(.window))

    // Done already, nothing shows at the first read, and the notch window stays.
    let done = makeStore(progress: .finished, statuses: nil)
    await done.send(.openHotkeyPressed)
    await done.send(.permissionStatusesChanged(OnboardingNeeds.allOff))
    #expect(done.state.openReason == .hotkey)
  }

  /// The end of the onboarding shows where Vortex lives: the notch window opens by itself, where the "Open Vortex"
  /// shortcut would open it, and only then.
  @Test
  func theNotchWindowOpensOnceTheOnboardingEnds() async {
    let store = makeStore(progress: .at(.done), statuses: nil)
    await launch(store, OnboardingNeeds.allOff)
    #expect(store.state.onboarding.presentation == .flow(.window))
    #expect(store.state.openReason == nil)
    // The onboarding's window coming closes the notch window, as at any launch.
    #expect(await notchWindow.next() == "dismiss")
    await store.send(.onboarding(.finishTapped))
    #expect(store.state.onboarding.presentation == .hidden)
    #expect(store.state.openReason == .hotkey)
    #expect(await notchWindow.next() == "present:hotkey")

    // The next launch opens nothing.
    let next = makeStore(progress: store.state.onboarding.progress, statuses: nil)
    await launch(next, OnboardingNeeds.allOff)
    #expect(next.state.openReason == nil)
  }

  /// A launch with nothing left on Done, as after "Restart and start", ends the onboarding and opens the window, and the
  /// chosen features run. A window opened before the first read stays as it is.
  @Test
  func aLaunchThatEndsTheOnboardingOpensTheNotchWindow() async {
    let store = makeStore(progress: .at(.done), statuses: nil, featuresChosen: false)
    await launch(store, OnboardingNeeds.allOn)
    #expect(store.state.onboarding.progress.completed)
    #expect(store.state.onboarding.presentation == .hidden)
    #expect(store.state.openReason == .hotkey)
    #expect(store.state.settings.featuresChosen)

    let opened = makeStore(progress: .at(.done), statuses: nil)
    await opened.send(.menuOpenTapped)
    await launch(opened, OnboardingNeeds.allOn)
    #expect(opened.state.openReason == .menuBarIcon)
    #expect(notchWindow.all.filter { $0 == "dismiss" }.isEmpty)
  }

  /// The window's events begin by telling which displays there are, and that may come after the launch opened the window:
  /// it stays. A display that comes or goes later closes it, as any window.
  @Test
  func theDisplaysReadAtLaunchLeaveTheWindowOpen() async {
    let store = makeStore(progress: .at(.done), statuses: nil)
    await launch(store, OnboardingNeeds.allOn)
    await store.send(.window(.screensRead(everyScreenHasNotch: false, anyScreenHasNotch: false)))
    #expect(store.state.openReason == .hotkey)
    #expect(!store.state.everyScreenHasNotch && !store.state.hasNotchScreen)
    await store.send(.window(.screensChanged(everyScreenHasNotch: true, anyScreenHasNotch: true)))
    #expect(store.state.openReason == nil)
  }

  /// A page that waited for the same relaunch shows instead of the window.
  @Test
  func aPageWaitingForTheRelaunchShowsInsteadOfTheNotchWindow() async {
    var progress = OnboardingProgress.at(.done)
    progress.pendingSingle = .screenRecording
    let store = makeStore(progress: progress, statuses: nil)
    await launch(store, OnboardingNeeds.allOn)
    #expect(store.state.onboarding.progress.completed)
    #expect(store.state.onboarding.single?.permission == .screenRecording)
    #expect(store.state.openReason == nil)
  }

  @Test
  func aPageRequestClosesTheNotchWindowFirst() async {
    let store = makeStore()
    await store.send(.openHotkeyPressed)
    #expect(await notchWindow.next() == "present:hotkey")
    await store.send(.permissionPageRequested(.screenRecording))
    #expect(await notchWindow.next() == "dismiss")
    await store.receive(\.onboarding.pageRequested)
    #expect(store.state.openReason == nil)
    #expect(store.state.onboarding.presentation == .single(.init(permission: .screenRecording, kind: .request), .window))
  }

  @Test
  func theFirstReadShowsAnUnfinishedOnboardingAtItsSavedPage() async {
    let store = makeStore(progress: .at(.permission(.screenRecording)), statuses: nil)
    await store.send(.permissionStatusesChanged(OnboardingNeeds.allOff))
    await store.receive(\.onboarding.launched)
    #expect(store.state.onboarding.presentation == .flow(.window))
    #expect(store.state.onboarding.page == .permission(.screenRecording))
  }

  @Test
  func theOnboardingFollowsFeaturesTurnedOnAndOff() async {
    let store = makeStore(progress: .at(.welcome))
    await store.send(.featureRemoved("tasks"))
    #expect(!store.state.onboarding.pages.contains(.permission(.screenRecording)))
    await store.send(.featureAdded("tasks"))
    #expect(store.state.onboarding.pages.contains(.permission(.screenRecording)))
  }

  // MARK: - The menu bar icon and Done's hint

  @Test
  func theMenuBarIconShowsWhileTheOnboardingIsUnfinishedOrVortexIsBlocked() {
    var settings = ShellSettings()
    settings.showMenuBarIcon = false
    var unfinished = ShellFeature.State(settings: settings, features: OnboardingNeeds.all)
    #expect(unfinished.isMenuBarIconVisible)
    unfinished.onboarding.progress.completed = true
    #expect(!unfinished.isMenuBarIconVisible)
    @Shared(.permissionStatuses) var shared
    $shared.withLock { $0 = OnboardingNeeds.allOff }
    unfinished.requiredPermissions = [.accessibility]
    #expect(unfinished.isMenuBarIconVisible)
  }

  @Test
  func donesHintNamesTheNotchWhileANotchDisplayIsConnected() async {
    let store = makeStore()
    #expect(store.state.onboarding.doneHint == .init(notch: .hover, menuBarIcon: true))
    // A notch display next to one without: the notch is still a way in, and the icon shows.
    await store.send(.window(.screensChanged(everyScreenHasNotch: false, anyScreenHasNotch: true)))
    #expect(store.state.onboarding.doneHint == .init(notch: .hover, menuBarIcon: true))
    // No notch display at all: only the menu bar.
    await store.send(.window(.screensChanged(everyScreenHasNotch: false, anyScreenHasNotch: false)))
    #expect(store.state.onboarding.doneHint == .init(notch: nil, menuBarIcon: true))
    // Notch only, hover off, icon hidden: the notch click.
    await store.send(.window(.screensChanged(everyScreenHasNotch: true, anyScreenHasNotch: true)))
    await store.send(.binding(.set(\.settings.showMenuBarIcon, false)))
    await store.send(.binding(.set(\.settings.openOnHover, false)))
    #expect(store.state.onboarding.doneHint == .init(notch: .click, menuBarIcon: false))
  }

  // MARK: - After an update

  /// The version these stores run; the onboarding keeps it as "0.1.3 (6)".
  static let thisVersion = AppVersion(short: "0.1.3", build: "6")
  static let previous = "0.1.2 (5)"

  /// An onboarding finished under `version`, with these permissions granted then.
  static func finished(grantedBefore: [Permission], version: String = previous) -> OnboardingProgress {
    var progress = OnboardingProgress.finished
    progress.version = version
    for permission in grantedBefore {
      progress.granted[permission] = version
    }
    return progress
  }

  /// All on, except these.
  static func allOn(but off: Permission...) -> [Permission: PermissionStatus] {
    var statuses = OnboardingNeeds.allOn
    for permission in off {
      statuses[permission] = .notGranted
    }
    return statuses
  }

  /// Removing a feature closes the permission page it asked for, once nothing added needs that permission; a page
  /// another feature still needs stays.
  @Test
  func removingAFeatureClosesThePageOnlyItAskedFor() async {
    let store = makeStore()
    await store.send(.permissionPageRequested(.screenRecording))
    await store.receive(\.onboarding.pageRequested)
    #expect(store.state.onboarding.single?.permission == .screenRecording)
    await store.send(.featureRemoved("tasks"))
    await store.receive(\.onboarding.closeTapped)
    #expect(store.state.onboarding.single == nil)

    await store.send(.permissionPageRequested(.notifications))
    await store.receive(\.onboarding.pageRequested)
    #expect(store.state.onboarding.single?.permission == .notifications)
    // Keys needs notifications too.
    await store.send(.featureRemoved("timer"))
    // Whatever the removal sends is handled by the time its Undo ends.
    await clock.advance(by: .seconds(5))
    await store.receive(\.undoExpired)
    #expect(store.state.onboarding.single?.permission == .notifications)
  }

  // MARK: - Choosing features

  /// Unchecking a feature on the Features page drops the pages of the permissions only it needs; checking it brings
  /// them back. Nothing starts meanwhile, and nothing is tried.
  @Test
  func choosingAFeatureAddsItsPermissionPage() async {
    let store = makeStore(progress: .at(.features), featuresChosen: false)
    store.dependencies.featuresClient.setEnabled = { _, _ in Issue.record("nothing starts before the user chooses") }
    #expect(store.state.onboarding.chosen.contains("tasks"))
    await store.send(.onboarding(.featureToggled("tasks")))
    #expect(!store.state.onboarding.chosen.contains("tasks"))
    #expect(!store.state.onboarding.pages.contains(.permission(.screenRecording)))
    await store.send(.onboarding(.featureToggled("tasks")))
    #expect(store.state.onboarding.pages.contains(.permission(.screenRecording)))
    #expect(store.state.runningFeatures.map(\.id) == [])
  }

  /// Accessibility's page shows only while keyboard cleaning, the utility that needs it, is chosen: Home, which used to
  /// bring it with its keyboard button, needs nothing.
  @Test
  func accessibilitysPageShowsOnlyWhileKeyboardCleaningIsChosen() async {
    let store = makeStore(progress: .at(.features), featuresChosen: false)
    #expect(store.state.onboarding.choosableUtilities.map(\.id) == ["keyboard"])
    #expect(store.state.onboarding.chosen.contains("keyboard"))
    #expect(store.state.onboarding.pages.contains(.permission(.accessibility)))
    await store.send(.onboarding(.featureToggled("keyboard")))
    #expect(!store.state.onboarding.pages.contains(.permission(.accessibility)))
    #expect(store.state.permissionCatalog.entry(for: .accessibility) == nil)
    await store.send(.onboarding(.featureToggled("keyboard")))
    #expect(store.state.onboarding.pages.contains(.permission(.accessibility)))
    #expect(store.state.permissionCatalog.entry(for: .accessibility)?.needs.map(\.feature) == ["keyboard"])
  }

  /// Leaving the Features page is the user's choice: the chosen features start.
  @Test
  func featuresStartWhenTheUserLeavesThePage() async {
    let started = LockIsolated<[String]>([])
    let store = makeStore(
      progress: .at(.features),
      statuses: nil,
      features: [OnboardingNeeds.timer, OnboardingNeeds.tasks, .shelf],
      featuresChosen: false
    )
    store.dependencies.featuresClient.setEnabled = { id, isEnabled in started.withValue { $0.append("\(id):\(isEnabled)") } }
    await store.send(.onboarding(.featureToggled("shelf")))
    await launch(store, OnboardingNeeds.allOff)
    #expect(store.state.onboarding.page == .features)
    await clock.advance(by: .milliseconds(300))
    await store.send(.onboarding(.nextTapped))
    #expect(store.state.settings.featuresChosen)
    // The start runs as an effect: let it.
    for _ in 0..<20 where started.value.isEmpty {
      await Task.yield()
    }
    #expect(started.value == ["timer:true", "tasks:true"])
  }

  /// Closing the onboarding on the Features page chooses what is checked.
  @Test
  func closingTheOnboardingChoosesTheCheckedFeatures() async {
    let store = makeStore(progress: .at(.features), statuses: nil, features: [OnboardingNeeds.timer], featuresChosen: false)
    store.dependencies.featuresClient.setEnabled = { _, _ in }
    await launch(store, OnboardingNeeds.allOff)
    #expect(!store.state.settings.featuresChosen)
    await store.send(.onboarding(.closeTapped))
    #expect(store.state.settings.featuresChosen)
  }

  /// The launch's first read, then its decision.
  func launch(_ store: TestStoreOf<ShellFeature>, _ statuses: [Permission: PermissionStatus]) async {
    await store.send(.permissionStatusesChanged(statuses))
    await store.receive(\.onboarding.launched)
  }

  /// A feature that declares Accessibility, so it has a yellow dot.
  static let typing = FeatureDescriptor(
    id: "typing", title: "Typing", symbol: "keyboard",
    permissionNeeds: [PermissionNeed(.accessibility, reason: "Types for you.")]
  )

  /// A new signature: System Settings still shows Vortex on, macOS denies the new build. The page opens by itself,
  /// with the hint to turn the switch off and on at once. Notifications go by the bundle id, which stays: no page.
  @Test
  func aPermissionTheUpdateDroppedOpensItsPageAtLaunchWithTheHintAtOnce() async {
    let store = makeStore(progress: Self.finished(grantedBefore: [.notifications, .screenRecording]), statuses: nil)
    await launch(store, Self.allOn(but: .notifications, .screenRecording))
    #expect(store.state.onboarding.presentation == .single(.init(permission: .screenRecording, kind: .afterUpdate), .window))
    #expect(store.state.onboarding.afterUpdate.isEmpty)
    #expect(await onboardingWindow.next() == "window+activate")
    #expect(store.state.onboarding.showsRecheckHint(.screenRecording))
    // This version is recorded after the check; the dropped grant stays as one from before. Only Accessibility and
    // Screen Recording are kept.
    #expect(store.state.onboarding.progress.version == "0.1.3 (6)")
    #expect(store.state.onboarding.progress.granted == [.accessibility: "0.1.3 (6)", .screenRecording: Self.previous])
    // Granted again: ✓, and the page closes.
    await store.send(.permissionStatusesChanged(OnboardingNeeds.allOn))
    await store.receive(\.onboarding.statusesChanged)
    #expect(store.state.onboarding.progress.granted[.screenRecording] == "0.1.3 (6)")
    await clock.advance(by: .milliseconds(1_500))
    await store.receive(\.onboarding.singleCloseElapsed)
    #expect(store.state.onboarding.presentation == .hidden)
  }

  /// Several pages open one after another in onboarding order: the next when one is closed or granted, skipping one
  /// granted meanwhile.
  @Test
  func severalPagesOpenOneAfterAnotherInOnboardingOrder() async {
    let features = OnboardingNeeds.all + [Self.typing]
    let both = Self.finished(grantedBefore: [.accessibility, .screenRecording])
    let store = makeStore(progress: both, statuses: nil, features: features)
    await launch(store, Self.allOn(but: .accessibility, .screenRecording))
    #expect(store.state.onboarding.presentation == .single(.init(permission: .accessibility, kind: .afterUpdate), .window))
    #expect(store.state.onboarding.afterUpdate == [.screenRecording])
    await store.send(.onboarding(.closeTapped))
    #expect(store.state.onboarding.presentation == .single(.init(permission: .screenRecording, kind: .afterUpdate), .window))
    await store.send(.onboarding(.closeTapped))
    #expect(store.state.onboarding.presentation == .hidden)

    let granting = makeStore(progress: both, statuses: nil, features: features)
    await launch(granting, Self.allOn(but: .accessibility, .screenRecording))
    await granting.send(.permissionStatusesChanged(Self.allOn(but: .screenRecording)))
    await granting.receive(\.onboarding.statusesChanged)
    await clock.advance(by: .milliseconds(1_500))
    await granting.receive(\.onboarding.singleCloseElapsed)
    #expect(granting.state.onboarding.presentation == .single(.init(permission: .screenRecording, kind: .afterUpdate), .window))

    let meanwhile = makeStore(progress: both, statuses: nil, features: features)
    await launch(meanwhile, Self.allOn(but: .accessibility, .screenRecording))
    await meanwhile.send(.permissionStatusesChanged(Self.allOn(but: .accessibility)))
    await meanwhile.receive(\.onboarding.statusesChanged)
    await meanwhile.send(.onboarding(.closeTapped))
    #expect(meanwhile.state.onboarding.presentation == .hidden)
  }

  /// Checked once per version: the next launch of the same version opens nothing, and the dot stays. The page, when a
  /// feature asks for it, still says at once to turn the switch off and on.
  @Test
  func theCheckRunsOncePerVersion() async {
    let store = makeStore(progress: Self.finished(grantedBefore: [.screenRecording]), statuses: nil)
    await launch(store, Self.allOn(but: .screenRecording))
    await store.send(.onboarding(.closeTapped))
    let next = makeStore(progress: store.state.onboarding.progress, statuses: nil)
    await launch(next, Self.allOn(but: .screenRecording))
    #expect(next.state.onboarding.presentation == .hidden)
    await next.send(.permissionPageRequested(.screenRecording))
    await next.receive(\.onboarding.pageRequested)
    #expect(next.state.onboarding.showsRecheckHint(.screenRecording))
  }

  /// Turned off under the version that granted it, a permission is the user's choice: no page after the next update,
  /// and no hint at once.
  @Test
  func aPermissionTurnedOffUnderTheVersionThatGrantedItIsForgotten() async {
    let store = makeStore(progress: Self.finished(grantedBefore: []), statuses: nil)
    await launch(store, OnboardingNeeds.allOn)
    #expect(store.state.onboarding.progress.granted[.screenRecording] == "0.1.3 (6)")
    await store.send(.permissionStatusesChanged(Self.allOn(but: .screenRecording)))
    await store.receive(\.onboarding.statusesChanged)
    #expect(store.state.onboarding.progress.granted[.screenRecording] == nil)
    #expect(!store.state.onboarding.showsRecheckHint(.screenRecording))

    let updated = makeStore(
      progress: store.state.onboarding.progress, statuses: nil, appVersion: AppVersion(short: "0.1.4", build: "7")
    )
    await launch(updated, Self.allOn(but: .screenRecording))
    #expect(updated.state.onboarding.presentation == .hidden)
  }

  /// Without another version or build, nothing opens.
  @Test
  func withoutAnUpdateNothingOpens() async {
    let store = makeStore(progress: Self.finished(grantedBefore: [.screenRecording], version: "0.1.3 (6)"), statuses: nil)
    await launch(store, Self.allOn(but: .screenRecording))
    #expect(store.state.onboarding.presentation == .hidden)
  }

  /// Only signature-bound permissions open a page: keyboard cleaning's Accessibility, a utility's own, with its yellow
  /// marks, opens as Screen Recording does, and says at once to turn the switch off and on. Without the utility added,
  /// nothing needs it, and nothing opens. Notifications, which a new signature keeps, neither open nor say so.
  @Test
  func onlySignatureBoundPermissionsAFeatureNeedsOpenAPage() async {
    let store = makeStore(progress: Self.finished(grantedBefore: [.accessibility, .notifications]), statuses: nil)
    await launch(store, Self.allOn(but: .accessibility, .notifications))
    #expect(store.state.onboarding.presentation == .single(.init(permission: .accessibility, kind: .afterUpdate), .window))
    #expect(store.state.onboarding.showsRecheckHint(.accessibility))
    await store.send(.onboarding(.closeTapped))
    await store.send(.permissionPageRequested(.notifications))
    await store.receive(\.onboarding.pageRequested)
    #expect(!store.state.onboarding.showsRecheckHint(.notifications))

    let without = makeStore(
      progress: Self.finished(grantedBefore: [.accessibility]), disabled: ["keyboard"], statuses: nil
    )
    await launch(without, Self.allOn(but: .accessibility))
    #expect(without.state.onboarding.presentation == .hidden)
  }

  /// An unfinished onboarding and blocked mode come first, and no page of the update waits after them.
  @Test
  func theOnboardingAndBlockedModeComeFirst() async {
    var unfinished = Self.finished(grantedBefore: [.screenRecording])
    unfinished.completed = false
    unfinished.page = OnboardingPage.basics.id
    let flow = makeStore(progress: unfinished, statuses: nil)
    await launch(flow, Self.allOn(but: .screenRecording))
    #expect(flow.state.onboarding.presentation == .flow(.window))
    #expect(flow.state.onboarding.afterUpdate.isEmpty)

    let blocked = makeStore(
      progress: Self.finished(grantedBefore: [.screenRecording]), required: [.accessibility], statuses: nil
    )
    await launch(blocked, Self.allOn(but: .accessibility, .screenRecording))
    #expect(blocked.state.onboarding.presentation == .single(.init(permission: .accessibility, kind: .blocked), .window))
    #expect(blocked.state.onboarding.afterUpdate.isEmpty)
    #expect(blocked.state.onboarding.progress.version == "0.1.3 (6)")
  }

  /// 0.1.1 and earlier kept no grants: a signature-bound permission Vortex had asked macOS for counts as granted then.
  /// That guess is never kept: the page the update opened shows the hint by itself, and a later page waits for System
  /// Settings again.
  @Test
  func anInstallFromBeforeTheRecordsCountsWhatVortexHadAskedFor() async {
    let asked: Set<Permission> = [.notifications, .screenRecording, .accessibility]
    let store = makeStore(progress: .finished, statuses: nil, askedBefore: asked)
    await launch(store, Self.allOn(but: .notifications, .screenRecording))
    #expect(store.state.onboarding.presentation == .single(.init(permission: .screenRecording, kind: .afterUpdate), .window))
    #expect(store.state.onboarding.afterUpdate.isEmpty)
    #expect(store.state.onboarding.progress.granted == [.accessibility: "0.1.3 (6)"])
    #expect(store.state.onboarding.showsRecheckHint(.screenRecording))
    #expect(!store.state.onboarding.showsRecheckHint(.notifications))
    await store.send(.onboarding(.closeTapped))
    await store.send(.permissionPageRequested(.screenRecording))
    await store.receive(\.onboarding.pageRequested)
    #expect(!store.state.onboarding.showsRecheckHint(.screenRecording))

    // A guess an earlier build left goes at the next launch too.
    var guessed = Self.finished(grantedBefore: [.screenRecording])
    guessed.granted[.screenRecording] = OnboardingFeature.State.earlierVersion
    let leftover = makeStore(progress: guessed, statuses: nil)
    await launch(leftover, Self.allOn(but: .screenRecording))
    #expect(leftover.state.onboarding.presentation == .hidden)
    #expect(leftover.state.onboarding.progress.granted[.screenRecording] == nil)

    // A fresh install shows the onboarding, whatever was asked.
    let fresh = makeStore(progress: OnboardingProgress(), statuses: nil, askedBefore: [.screenRecording])
    await launch(fresh, Self.allOn(but: .screenRecording))
    #expect(fresh.state.onboarding.presentation == .flow(.window))
  }

  /// A notch window opened before the first read closes when an update's page shows then.
  @Test
  func aNotchWindowOpenAtTheFirstReadClosesForAPageOfTheUpdate() async {
    let store = makeStore(progress: Self.finished(grantedBefore: [.screenRecording]), statuses: nil)
    await store.send(.openHotkeyPressed)
    #expect(store.state.openReason == .hotkey)
    await launch(store, Self.allOn(but: .screenRecording))
    #expect(store.state.openReason == nil)
    #expect(store.state.onboarding.presentation == .single(.init(permission: .screenRecording, kind: .afterUpdate), .window))
  }
}
