import AppKit
import ComposableArchitecture
import FeatureRegistry
import VortexCore
import VortexPlatform

/// Starts the shell: loads settings, creates the store and puts the notch, window and menu bar icon on screen.
@MainActor
public final class ShellController: NSObject {
  private let store: StoreOf<ShellFeature>
  /// A quit waiting for the features' settings writes (`shouldTerminate`), until it is let go.
  private var heldQuit: HeldQuit?
  private var continueSetupItem: NSMenuItem?
  private var continueSetupObservation: ObserveToken?
  #if DEBUG
    private var qaReadiness: ObserveToken?
    private var isQAStarted = false
  #endif

  override public init() {
    @Dependency(\.settingsClient) var settingsClient
    @Dependency(\.systemClient) var system
    @Dependency(\.onboardingProgress) var onboardingProgress
    @Dependency(\.permissionsClient) var permissions
    @Dependency(\.installHistory) var installHistory
    @Dependency(\.launchGuard) var launchGuard
    @Dependency(\.locale) var locale
    @Dependency(\.timeZone) var timeZone
    // Plain data: no feature's code runs to describe it.
    let descriptors = FeatureRegistry.all.map { $0.descriptor }
    // How the last launch ended, read before any feature's code runs: a crash stops the feature it is blamed on, or
    // opens safe mode. From here on a crash leaves its mark.
    let verdict = launchGuard.begin(Set(descriptors.filter(\.isBuiltIn).map(\.id)))
    // Before the shell state settles them as an update: a fresh install gets the recommended features, not yet chosen.
    var settings = settingsClient.load()
    let isFreshInstall = installHistory.isFresh()
    let needsSave = settings.prepareLaunch(
      all: descriptors,
      isFreshInstall: isFreshInstall,
      verdict: verdict,
      version: AppVersion.current.full
    )
    #if DEBUG
      // A new QA run started with `--qa-features` has them added and chosen, as after the Features page.
      if isFreshInstall, let chosen = QALaunch.current.options?.features {
        settings.addedFeatures = descriptors.filter { feature in
          switch chosen {
          case .all: true
          case let .ids(ids): feature.isBuiltIn || ids.contains(feature.id)
          }
        }.map(\.id)
        settings.featuresChosen = true
      }
    #endif
    // Written at once, so neither the first settling nor a feature stopped now is lost if Vortex quits uncleanly before
    // it saves anything else.
    if needsSave { try? settingsClient.save(settings) }
    let state = ShellFeature.State(
      settings: settings,
      features: descriptors,
      language: system.language(),
      onboarding: onboardingProgress.load(),
      stepFeatures: Set(descriptors.filter(\.hasOnboardingStep).map(\.id)),
      askedBefore: permissions.requested(),
      isSafeMode: verdict == .safeMode,
      isFreshInstall: isFreshInstall,
      locale: locale,
      timeZone: timeZone,
      defaultHomeLayout: FeatureRegistry.defaultHomeLayout,
      countryHomeLayouts: FeatureRegistry.countryHomeLayouts
    )
    store = Store(initialState: state) {
      ShellFeature()
    }
    super.init()
  }

  public func start() {
    #if DEBUG
      // In a QA run, any window that lands on a display is a violation from here on, before the first one shows.
      QA.guardWindows()
    #endif
    // Never shown, but its Edit menu gives the editing shortcuts to windows Vortex doesn't make, such as Quick Look's.
    NSApp.mainMenu = MainMenu()
    WindowController.shared.install(content: ShellWindowView(store: store), menu: makeMenu())
    installOnboarding()
    store.send(.task)
    // A crash after the first 15 s, outside any call into a feature, no longer opens safe mode.
    @Dependency(\.launchGuard) var launchGuard
    Task {
      try? await Task.sleep(for: .seconds(15))
      launchGuard.markStable()
    }
    #if DEBUG
      // A QA run takes commands only on its own channel, never the debug notifications every debug build answers.
      if QA.isActive {
        ShellQA.install(store: store)
        startQAWhenReady()
      } else {
        listenForDebugCommands()
      }
    #endif
  }

  #if DEBUG
    /// A QA run says it is ready (and starts listening) only once the shell hears window events and every feature is
    /// started, so the first command never lands before them or before a feature's own commands exist.
    private func startQAWhenReady() {
      WindowController.shared.qaOnEventsSubscribed = { [weak self] in self?.startQAIfReady() }
      qaReadiness = observe { [weak self] in
        guard let self else { return }
        _ = self.store.isStarted
        self.startQAIfReady()
      }
    }

    private func startQAIfReady() {
      guard !isQAStarted, store.isStarted, WindowController.shared.qaHasEventsSubscriber else { return }
      isQAStarted = true
      QA.start()
    }
  #endif

  #if DEBUG
    /// Call first in main.swift, before anything else: a QA run (`--qa <name>`) gets its own folder and simulated
    /// system clients before anything reads one, and a bad `--qa` stops the app here. Nothing happens without `--qa`.
    public static func prepareQA() {
      QA.bootstrap()
    }

    /// Whether the app with this process id is the same kind of instance as this one: the same QA run, or both plain
    /// Vortex. Only those take over from each other.
    public static func isSameQARun(pid: pid_t) -> Bool {
      QA.isSameRun(pid: pid)
    }
  #endif

  /// Call before creating the shell: a release build kept outside /Applications and ~/Applications offers to move
  /// there (MoveToApplications). True when it moved: Vortex quits and opens again from /Applications, so nothing of this
  /// launch should start. Debug builds, QA runs among them, never ask.
  public static func moveToApplicationsIfAccepted() -> Bool {
    #if DEBUG
      false
    #else
      MoveToApplications().offer()
    #endif
  }

  /// Files opened with Vortex (`vortex shelf add`, `open -a Vortex`): they go to the feature that takes files.
  /// Works before `start()`, for files that launch the app.
  public func receiveFiles(_ urls: [URL]) {
    store.send(.filesReceived(urls))
  }

  /// Writes the settings at once; called when the app is about to quit, so a pending change is not lost.
  public func saveSettings() {
    @Dependency(\.settingsClient) var settingsClient
    try? settingsClient.save(store.settings)
  }

  /// The answer to `applicationShouldTerminate`, called while the quit's Apple event is current.
  ///
  /// A quit System Settings asked for, by its «Quit & Reopen» after a permission that needs a relaunch, opens Vortex
  /// again by itself, as System Settings does only while it still runs; the onboarding then resumes at its page.
  /// Vortex's own Quit, ⌘Q, logout and every other sender just quit (`QuitRequest`).
  ///
  /// A quit within a second of a feature's settings write first waits for the change swift-sharing may still hold
  /// (`SettingsWrites`), whose write runs on the main queue meanwhile. Another app's quit, whose sender waits for the
  /// answer, is answered later. Vortex's own is asked for from the main queue, which AppKit keeps waiting while it waits
  /// for a later answer: it is cancelled and asked for again.
  public func shouldTerminate() -> NSApplication.TerminateReply {
    @Dependency(\.systemClient) var system
    let isAppleEvent = QuitRequest.isAppleEvent()
    if QuitRequest.reopens(senderBundleID: QuitRequest.currentSenderBundleID()) { system.reopenAfterQuit() }
    switch heldQuit {
    case .letGo:
      return .terminateNow
    case .answeredLater:
      return .terminateLater
    case .askedAgain:
      // Another app's quit that comes meanwhile is answered when the wait is over.
      guard isAppleEvent else { return .terminateCancel }
      heldQuit = .answeredLater
      return .terminateLater
    case nil:
      let lastWrite = SettingsWrites.lastWrite(features: store.features.map(\.id), in: DataFolder.url)
      guard let wait = SettingsWrites.wait(lastWrite: lastWrite, now: .now) else { return .terminateNow }
      heldQuit = isAppleEvent ? .answeredLater : .askedAgain
      let timer = Timer(timeInterval: wait, repeats: false) { [weak self] _ in
        MainActor.assumeIsolated { self?.letQuitGo() }
      }
      // In the common modes, which hold the modal panel mode AppKit runs while it waits for a later answer.
      RunLoop.main.add(timer, forMode: .common)
      return isAppleEvent ? .terminateLater : .terminateCancel
    }
  }

  /// The held quit's wait is over, and with it the settings writes it waited for: it goes ahead.
  private func letQuitGo() {
    let held = heldQuit
    heldQuit = .letGo
    if held == .answeredLater {
      NSApp.reply(toApplicationShouldTerminate: true)
    } else {
      NSApp.terminate(nil)
    }
  }

  /// A quit that waits: answered when the wait is over (another app asked, and waits for the answer), asked for again
  /// then (Vortex asked itself), or let go, its wait over.
  private enum HeldQuit {
    case answeredLater, askedAgain, letGo
  }

  /// The onboarding's window and guide panel, driven by the shell's store.
  private func installOnboarding() {
    let onboarding = store.scope(state: \.onboarding, action: \.onboarding)
    let controller = OnboardingWindowController.shared
    controller.install(
      window: OnboardingView(store: onboarding, step: { FeatureViews.shared.onboardingStep($0) }),
      panel: GuidePanelView(store: onboarding)
    )
    controller.onClose = { [store] in store.send(.onboarding(.closeTapped)) }
    controller.onEscape = { [store] in store.send(.onboarding(.escapePressed)) }
    controller.onQuit = { [store] in store.send(.quitButtonTapped) }
    // «Continue setup» shows whenever the onboarding isn't completed, blocked or not.
    continueSetupObservation = observe { [weak self] in
      guard let self else { return }
      self.continueSetupItem?.isHidden = self.store.onboarding.progress.completed
    }
    #if DEBUG
      if QA.isActive { OnboardingQA.install(store: store) }
    #endif
  }

  /// Menu of the menu bar icon, shown on right click. Each item has an identifier, which QA's `entry kind=menu item=…`
  /// names.
  private func makeMenu() -> NSMenu {
    let menu = NSMenu()
    func add(_ title: String, _ action: Selector, key: String, id: String) {
      let item = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
      item.target = self
      item.identifier = NSUserInterfaceItemIdentifier(id)
    }
    add(String(localized: "Continue setup", bundle: .module), #selector(continueSetupFromMenu), key: "", id: "continueSetup")
    continueSetupItem = menu.items.last
    continueSetupItem?.isHidden = store.onboarding.progress.completed
    add(String(localized: "Open Vortex", bundle: .module), #selector(openFromMenu), key: "", id: "open")
    add(String(localized: "Settings…", bundle: .module), #selector(openSettingsFromMenu), key: ",", id: "settings")
    menu.addItem(.separator())
    add(String(localized: "Quit Vortex", bundle: .module), #selector(quitFromMenu), key: "q", id: "quit")
    return menu
  }

  @objc private func continueSetupFromMenu() {
    store.send(.continueSetupTapped)
  }

  @objc private func openFromMenu() {
    store.send(.menuOpenTapped)
  }

  @objc private func openSettingsFromMenu() {
    store.send(.menuSettingsTapped)
  }

  @objc private func quitFromMenu() {
    store.send(.quitButtonTapped)
  }

  #if DEBUG
    /// Lets scripts drive a debug build without touching the pointer, through distributed notifications:
    /// `io.github.ortexisartem.vortex.debug.toggle` opens or closes the window as the shortcut does,
    /// `io.github.ortexisartem.vortex.debug.indicator` shows or hides a test indicator in the notch,
    /// `io.github.ortexisartem.vortex.debug.permissions` asks now for Automation of the running browsers,
    /// `io.github.ortexisartem.vortex.debug.tab` switches to a tab (userInfo `id`: a feature id, or `settings` with an
    /// optional `section`).
    private func listenForDebugCommands() {
      let center = DistributedNotificationCenter.default()
      center.addObserver(
        forName: Notification.Name("io.github.ortexisartem.vortex.debug.tab"),
        object: nil,
        queue: .main
      ) { [store] note in
        let info = note.userInfo as? [String: String] ?? [:]
        let id = info["id"] ?? ""
        MainActor.assumeIsolated {
          _ = store.send(.tabSelected(id == "settings" ? .settings : .feature(id)))
          // `section`: general, activation or features.
          if let section = ShellFeature.SettingsSection.allCases.first(where: { "\($0)" == info["section"] }) {
            _ = store.send(.binding(.set(\.settingsSection, section)))
          }
        }
      }
      center.addObserver(
        forName: Notification.Name("io.github.ortexisartem.vortex.debug.permissions"),
        object: nil,
        queue: .main
      ) { _ in
        // Automation of each running browser; the system asks once for each. Screen Recording has its page.
        MainActor.assumeIsolated { FrontWindowClient.askForBrowserAutomation() }
      }
      center.addObserver(
        forName: Notification.Name("io.github.ortexisartem.vortex.debug.toggle"),
        object: nil,
        queue: .main
      ) { [store] _ in
        MainActor.assumeIsolated { _ = store.send(.openHotkeyPressed) }
      }
      center.addObserver(
        forName: Notification.Name("io.github.ortexisartem.vortex.debug.indicator"),
        object: nil,
        queue: .main
      ) { _ in
        @Shared(.notchIndicators) var indicators
        $indicators.withLock { indicators in
          indicators["debug"] = indicators["debug"] == nil
            ? NotchIndicator(leading: [.progress(0.7)], trailing: [.text("8:42")])
            : nil
        }
      }
    }
  #endif
}
