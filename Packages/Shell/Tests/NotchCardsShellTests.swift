import ComposableArchitecture
import Foundation
import Testing
import VortexCore
import VortexPlatform

@testable import VortexShell

/// Requests at the closed notch and the rest of the shell: the mark's ear and its word, Vortex's window, the features
/// that run. NotchCardsTests has the rules of the requests themselves.
@MainActor
struct NotchCardsShellTests {
  let store: StoreOf<ShellFeature>
  let answers = CallLog()
  let panel = CallLog()
  private let time = LockIsolated(Duration.zero)
  @Shared(.notchIndicators) var indicators

  static let claude = FeatureDescriptor(id: "claude", title: "Claude", symbol: "sparkles")

  init() {
    let state = ShellFeature.State(
      features: [.home, .timer, .shelf, Self.claude, .agents, .screenText, OnboardingNeeds.keyboard], onboarding: .finished
    )
    store = Store(initialState: state) {
      ShellFeature()
    } withDependencies: { [answers, panel, time] in
      $0.activeAppClient.activations = { .finished }
      $0.activeAppClient.terminations = { .finished }
      $0.activeAppClient.frontmost = { "app" }
      $0.hotkeyClient.presses = { _ in .finished }
      $0.permissionPage.requests = { .finished }
      $0.permissionsClient.updates = { .finished }
      // No time passes by itself: `look` says how late it is.
      $0.continuousClock = ManualClock()
      $0.elapsedTime = { time.value }
      $0.inputActivityClient.sinceLastInput = { .zero }
      $0.inputActivityClient.sinceLastKey = { .seconds(60) }
      $0.inputActivityClient.isMouseButtonDown = { false }
      $0.cardPanel.events = { .finished }
      $0.cardPanel.present = { _ in panel.record("present") }
      $0.cardPanel.dismiss = { panel.record("dismiss") }
      $0.cardPanel.isPlaceTaken = { false }
      $0.notchCardClient.send = { answer, feature in answers.record("\(feature): \(answer)") }
      $0.featuresClient.setEnabled = { _, _ in }
      $0.launchAtLoginClient.status = { .disabled }
      $0.notchRequests = .liveValue
      $0.onboardingProgress.save = { _ in }
      $0.onboardingWindow.present = { _, _ in }
      $0.onboardingWindow.hide = { _ in }
      $0.permissionsClient.refresh = {}
      $0.permissionsClient.request = { _ in }
      $0.permissionsClient.setFrequentChecks = { _ in }
      $0.settingsClient.save = { _ in }
      $0.systemClient.applyTheme = { _ in }
      $0.systemClient.undoSleepDisabledLeftOn = { false }
      $0.systemSettingsNamesClient.names = { SystemSettingsNames(privacyAndSecurity: "", accessibility: "") }
      $0.windowClient.events = { .finished }
      $0.windowClient.present = { _ in }
      $0.windowClient.dismiss = {}
      $0.windowClient.setAcceptsFiles = { _ in }
      $0.windowClient.setHiddenIndicatorOwners = { _ in }
      $0.windowClient.setMenuBarIconVisible = { _ in }
      $0.windowClient.setSidebarColumns = { _ in }
      $0.windowClient.setSize = { _ in }
      $0.windowClient.flash = { _ in }
    }
  }

  // MARK: What the test stands for

  func ask(_ cards: NotchCard..., lines: [NotchLine] = [], from feature: FeatureID = "claude") {
    @Shared(.notchCards) var asked
    $asked.withLock { $0[feature] = NotchCards(cards: cards, lines: lines) }
    store.send(.notchCardsChanged(asked))
  }

  /// So much later the rules look again, and the person sits at the Mac with his hands off it.
  func look(after duration: Duration) {
    time.withValue { $0 += duration }
    store.send(.cards(.timePassed))
    store.send(.cards(.personRead(Person())))
  }

  /// A request of claude's on the card, which came by itself.
  func bringOut() {
    ask(.question("push"))
    look(after: .seconds(1))
    #expect(inSight == "push")
  }

  /// The same in the mark, once its time on the card is over.
  func fold() {
    bringOut()
    look(after: .untilItFolds)
    #expect(inSight == nil && store.cards.mark?.count == 1)
  }

  var inSight: String? { store.cards.inSight?.id }

  /// The pointer comes to an ear, or to the notch itself, and stays for as long as hovering takes.
  func hover(on ear: FeatureID?) {
    store.send(.window(.notchPointerOver(feature: ear)))
    store.send(.window(.notchHoverChanged(isInside: true)))
    store.send(.hoverDelayElapsed)
  }

  func click(on ear: FeatureID?) { store.send(.window(.notchClicked(feature: ear))) }

  // MARK: The mark

  /// The mark stands where its feature's own ears were, and its ear leads to the card, whatever a click on the notch does.
  @Test(arguments: [false, true])
  func theMarksEarCallsTheCardBackByClickAndByHover(isHover: Bool) {
    $indicators.withLock { $0["claude"] = NotchIndicator(leading: [.symbol("sparkles")], trailing: [.text("3")]) }
    store.send(.binding(.set(\.settings.openOnClick, false)))
    fold()
    let ears = NotchEars(indicators: indicators)
    #expect(ears.left == [.symbol("ellipsis.bubble")] && ears.right.isEmpty)
    if isHover { hover(on: ears.leftFeature) } else { click(on: ears.leftFeature) }
    #expect(inSight == "push" && store.cards.open?.isCalled == true)
    #expect(!store.isOpen)
    // On the card it says the same as in the ears, so there claude shows nothing.
    #expect(NotchEars(indicators: indicators).isEmpty)
  }

  /// Hovering the mark has called the card just before the click meant for the mark, and another ear stands there now.
  @Test
  func aClickOnTheMarkRightAfterHoveringItOpensNothing() {
    $indicators.withLock {
      $0["timer"] = NotchIndicator(leading: [.progress(0.5)], trailing: [.text("8:42")], priority: 10)
    }
    fold()
    #expect(NotchEars(indicators: indicators).leftFeature == NotchCardsFeature.Mark.ear)
    hover(on: NotchCardsFeature.Mark.ear)
    #expect(NotchEars(indicators: indicators).leftFeature == "timer")
    look(after: .milliseconds(499))
    click(on: "timer")
    #expect(inSight == "push" && !store.isOpen)
    // Once he has had the time to see the card, the ear is the timer's.
    look(after: .milliseconds(1))
    click(on: "timer")
    #expect(store.isOpen && store.selectedTab == .feature("timer"))
  }

  @Test
  func theMarkCountsFromTwoOnAndSaysSomethingIsWrong() {
    ask(.question("push"), .question("merge"), .question("deploy"))
    look(after: .seconds(1))
    look(after: .untilItFolds)
    #expect(NotchEars(indicators: indicators).left == [.symbol("ellipsis.bubble"), .text("3")])
    ask(.question("push"), .problem("limits"))
    look(after: .seconds(1))
    #expect(NotchEars(indicators: indicators).left == [.symbol("exclamationmark.bubble"), .text("2")])
    ask()
    #expect(NotchEars(indicators: indicators).isEmpty)
  }

  @Test
  func anotherEarAndTheNotchOpenVortexAsBefore() {
    fold()
    for open in [click, hover] {
      for ear in ["timer", nil] {
        open(ear)
        #expect(store.isOpen && store.selectedTab == .feature(ear ?? "home"))
        #expect(inSight == nil && store.cards.mark?.count == 1)
        store.send(.window(.escapePressed))
      }
    }
  }

  /// Without a notch the mark is a word beside the icon: it leads to the card, also from the open window, which goes; the
  /// icon still opens the window.
  @Test(arguments: [false, true])
  func theMenuBarsWordCallsTheCardBack(isOpen: Bool) {
    fold()
    #expect(!NotchEars(indicators: indicators).menuBarText.isEmpty)
    if isOpen {
      store.send(.window(.menuBarIconClicked))
      #expect(store.isOpen)
    }
    store.send(.window(.menuBarTextClicked(NotchCardsFeature.Mark.ear)))
    #expect(inSight == "push" && !store.isOpen)
    // The window opens over the card as ever.
    store.send(.window(.menuBarIconClicked))
    #expect(inSight == nil && store.isOpen)
  }

  /// A cover keeps the window open, and nothing comes out over it.
  @Test
  func underACoverNoEarCallsACard() async {
    fold()
    @Shared(.windowCover) var cover
    $cover.withLock { $0 = WindowCover(feature: "keyboard") }
    store.send(.windowCoverChanged(cover))
    #expect(store.isOpen)
    for ear in [NotchCardsFeature.Mark.ear, "agents"] {
      click(on: ear)
      store.send(.window(.menuBarTextClicked(ear)))
      #expect(inSight == nil && store.isOpen)
    }
    $cover.withLock { $0 = nil }
    store.send(.windowCoverChanged(cover))
    click(on: NotchCardsFeature.Mark.ear)
    #expect(await nobodyHasHeardAnything())
  }

  // MARK: The ear of a feature without a tab

  /// The next answer anyone hears is a press that comes now.
  func nobodyHasHeardAnything() async -> Bool {
    if inSight == nil { bringOut() }
    look(after: .milliseconds(500))
    store.send(.cards(.buttonPressed(.init(feature: "claude", card: "push"), button: "yes")))
    return await answers.next(timeout: .seconds(60)) == #"claude: pressed(card: "push", button: "yes")"#
  }

  enum Way: CaseIterable { case click, hover, clickInTheMenuBar }

  func point(at ear: FeatureID, by way: Way) {
    switch way {
    case .click: click(on: ear)
    case .hover: hover(on: ear)
    case .clickInTheMenuBar: store.send(.window(.menuBarTextClicked(ear)))
    }
  }

  /// It has nothing of its own to open: the feature shows what it has, and Vortex's window stays closed, whatever a click
  /// on the notch does.
  @Test(arguments: Way.allCases)
  func aTablessEarTellsItsFeature(way: Way) async {
    store.send(.binding(.set(\.settings.openOnClick, false)))
    point(at: "agents", by: way)
    #expect(!store.isOpen)
    #expect(await answers.next(timeout: .seconds(60)) == "agents: earPressed")
  }

  /// What it shows comes out in place of the open window, as the mark's requests do.
  @Test(arguments: [Way.click, .clickInTheMenuBar])
  func aTablessEarClosesTheWindowFirst(way: Way) async {
    click(on: nil)
    #expect(store.isOpen)
    point(at: "agents", by: way)
    #expect(!store.isOpen)
    #expect(await answers.next(timeout: .seconds(60)) == "agents: earPressed")
  }

  /// Pointing at it does nothing then, and neither while a card or a line is out.
  @Test
  func withoutOpenOnHoverOnlyAClickDoes() async {
    store.send(.binding(.set(\.settings.openOnHover, false)))
    store.send(.window(.notchPointerOver(feature: "agents")))
    store.send(.window(.notchHoverChanged(isInside: true)))
    #expect(!store.isOpen)
    store.send(.window(.notchHoverChanged(isInside: false)))
    ask(lines: [.news("done", staysFor: .seconds(10))])
    look(after: .zero)
    #expect(store.cards.line?.id == "done")
    hover(on: "agents")
    ask()
    click(on: "agents")
    #expect(!store.isOpen)
    #expect(await answers.next(timeout: .seconds(60)) == "agents: earPressed")
    #expect(await nobodyHasHeardAnything())
  }

  /// A feature's own tab opens as ever; for a utility, which has none, the last one.
  @Test
  func aTimersEarStillOpensTheTimer() async {
    for way in [Way.click, .hover] {
      point(at: "timer", by: way)
      #expect(store.isOpen && store.selectedTab == .feature("timer"))
      store.send(.window(.escapePressed))
      point(at: "screentext", by: way)
      #expect(store.isOpen && store.selectedTab == .feature("home"))
      store.send(.window(.escapePressed))
    }
    // Its text beside the icon means the icon.
    point(at: "timer", by: .clickInTheMenuBar)
    #expect(store.isOpen && store.selectedTab == .feature("home"))
    point(at: "timer", by: .clickInTheMenuBar)
    #expect(!store.isOpen)
    #expect(await nobodyHasHeardAnything())
  }

  /// Its ear goes as it stops; a click that was on its way opens the last tab.
  @Test
  func aFeatureThatIsOffHearsNothing() async {
    store.send(.featureRemoved("agents"))
    for way in Way.allCases {
      point(at: "agents", by: way)
      #expect(store.isOpen && store.selectedTab == .feature("home"))
      store.send(.window(.escapePressed))
    }
    #expect(await nobodyHasHeardAnything())
  }

  /// The mark comes and goes over its feature's own entry: that one neither flashes again nor loses its alarm.
  @Test
  func theMarkNeitherFlashesNorSilencesItsFeature() {
    let orange = ColorValue(hex: 0xFF9500)
    var seen: [FeatureID: Int] = [:]
    func flash() -> ColorValue? { NotchEars.flash(indicators, seen: &seen) }
    $indicators.withLock {
      $0["claude"] = NotchIndicator(leading: [.symbol("sparkles")], trailing: [], flash: 3, flashColor: orange, alarm: 1)
    }
    #expect(flash() == orange)
    fold()
    #expect(NotchEars(indicators: indicators).leftFeature != "claude")
    #expect(flash() == nil)
    #expect(NotchEars.unseenAlarm(indicators, seen: [:]) == orange)
    // Also while its own entry is gone for a while.
    $indicators.withLock { $0["claude"] = nil }
    #expect(flash() == nil)
    $indicators.withLock {
      $0["claude"] = NotchIndicator(leading: [.symbol("sparkles")], trailing: [], flash: 3, flashColor: orange)
    }
    #expect(flash() == nil)
    ask()
    #expect(NotchEars(indicators: indicators).leftFeature == "claude")
    #expect(flash() == nil)
  }

  // MARK: Vortex's window

  /// The pointer on the notch over an open card opens nothing; a click does.
  @Test
  func hoverOpensNothingWhileACardIsOut() {
    bringOut()
    hover(on: nil)
    hover(on: "timer")
    #expect(inSight == "push" && !store.isOpen)
    click(on: "timer")
    #expect(inSight == nil && store.isOpen && store.selectedTab == .feature("timer"))
  }

  /// There it holds a line of news instead. The mark beside the line still calls the card.
  @Test
  func hoverOpensNothingWhileALineIsOut() {
    fold()
    ask(.question("push"), lines: [.news("done", staysFor: .seconds(10))])
    look(after: .zero)
    hover(on: nil)
    hover(on: "timer")
    #expect(store.cards.line?.id == "done" && !store.isOpen)
    hover(on: NotchCardsFeature.Mark.ear)
    #expect(inSight == "push" && !store.isOpen)
  }

  /// Whatever opens it: the window, on which a file may be dropped, or the onboarding's page.
  @Test(arguments: [
    ShellFeature.Action.window(.notchClicked(feature: nil)), .openHotkeyPressed, .window(.fileDragEnteredNotch),
    .permissionPageRequested(.accessibility),
  ])
  func openingVortexPutsTheCardAwayAndClosingBringsItBack(opening: ShellFeature.Action) {
    bringOut()
    store.send(opening)
    #expect(store.isVortexOpen)
    #expect(inSight == nil && store.cards.mark?.count == 1)
    look(after: .seconds(60))
    #expect(inSight == nil)
    store.send(store.isOpen ? .window(.escapePressed) : .onboarding(.closeTapped))
    #expect(!store.isVortexOpen)
    look(after: .milliseconds(999))
    #expect(inSight == nil)
    look(after: .milliseconds(1))
    #expect(inSight == "push")
  }

  /// The panel that guides to a permission steps aside for another app: nothing of Vortex shows then.
  @Test
  func aGuidePanelHoldsARequestOnlyWhileItShows() {
    store.send(.permissionStatusesChanged(OnboardingNeeds.allOff))
    store.send(.permissionPageRequested(.accessibility))
    store.send(.onboarding(.turnOnTapped(.accessibility)))
    store.send(.appActivated("com.apple.systempreferences"))
    ask(.question("push"))
    look(after: .seconds(1))
    look(after: .seconds(1))
    #expect(inSight == nil && store.cards.mark?.count == 1)
    store.send(.appActivated("com.apple.Safari"))
    look(after: .seconds(1))
    #expect(inSight == "push")
    store.send(.appActivated("com.apple.systempreferences"))
    #expect(inSight == nil)
  }

  /// Nobody asked as it opened: the first request learns of it.
  @Test
  func aRequestThatComesWhileVortexIsOpenWaits() {
    click(on: nil)
    ask(.question("push"))
    look(after: .seconds(1))
    #expect(inSight == nil && store.cards.mark?.count == 1)
    // Taken back and asked again once Vortex has closed.
    ask()
    click(on: nil)
    bringOut()
  }

  // MARK: The rest

  /// All of it goes at once and unanswered, under the pointer too.
  @Test
  func aStoppedFeatureLosesItsCards() async {
    ask(.question("stop"), from: "timer")
    ask(.question("push"), lines: [.news("done")])
    look(after: .seconds(1))
    look(after: .milliseconds(250))
    store.send(.cards(.nextPressed))
    #expect(inSight == "push")
    store.send(.cards(.panel(.pointerChanged(isInside: true))))
    store.send(.featureRemoved("claude"))
    #expect(inSight == "stop" && store.cards.position?.count == 1)
    #expect(store.cards.news.isEmpty)
    // What it left behind doesn't count as others ask.
    ask(.question("stop"), .question("start"), from: "timer")
    #expect(store.cards.requests.map(\.id.feature) == ["timer", "timer"])
    // Nobody heard of an end: the first answer is the next press.
    look(after: .milliseconds(500))
    store.send(.cards(.buttonPressed(.init(feature: "timer", card: "stop"), button: "yes")))
    #expect(await answers.next() == #"timer: pressed(card: "stop", button: "yes")"#)
  }

  @Test
  func anAlarmAndTheAppInFrontHoldARequest() {
    store.send(.window(.alarmChanged(isUnseen: true)))
    store.send(.appActivated("app"))
    ask(.question("push"), .question("merge", app: "app"))
    look(after: .seconds(1))
    #expect(store.cards.requests.map(\.held?.by) == [.alarm, .itsApp])
    store.send(.window(.alarmChanged(isUnseen: false)))
    look(after: .seconds(1))
    #expect(inSight == "push")
  }

  /// Another display comes or goes: what is out is placed anew, on the display with the pointer.
  @Test
  func newDisplaysPlaceTheCardAnew() async {
    store.send(.window(.screensChanged(everyScreenHasNotch: false)))
    bringOut()
    #expect(await panel.next() == "present")
    store.send(.window(.screensChanged(everyScreenHasNotch: true)))
    #expect(await panel.next() == "present")
    #expect(panel.all == ["present", "present"] && inSight == "push")
  }

  /// From the launch on the shell hears what features ask, also before that, and knows the app in front.
  @Test(.timeLimit(.minutes(10)))
  func theLaunchHearsWhatIsAsked() async {
    @Shared(.notchCards) var asked
    $asked.withLock { $0["claude"] = NotchCards(cards: [.question("push", app: "app")]) }
    store.send(.task)
    while store.cards.requests.map(\.id.card) != ["push"] || store.cards.frontApp != "app", !Task.isCancelled {
      await Task.yield()
    }
    // Every change is heard, however fast they come: taken back and asked again, it is a new request.
    let first = store.cards.requests.first?.cameAt
    time.setValue(.seconds(5))
    $asked.withLock { $0["claude"]?.cards = [] }
    $asked.withLock { $0["claude"]?.cards = [.question("push"), .question("merge")] }
    while store.cards.requests.count != 2, !Task.isCancelled { await Task.yield() }
    #expect(first == .zero && store.cards.requests.map(\.cameAt) == [.seconds(5), .seconds(5)])
  }
}
