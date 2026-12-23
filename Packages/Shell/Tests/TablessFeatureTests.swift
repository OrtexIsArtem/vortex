import ComposableArchitecture
import Foundation
import Testing
import VortexCore

@testable import VortexShell

extension FeatureDescriptor {
  /// A recommended utility, as Screen Text: its utility action, its settings, its shortcut and the notch are all it
  /// shows.
  static let screenText = FeatureDescriptor(
    id: "screentext", title: "Screen Text", symbol: "text.viewfinder", kind: .utility, isRecommended: true
  )
  /// A feature that lives at the notch and has no tab.
  static let agents = FeatureDescriptor(id: "agents", title: "Agents", symbol: "ellipsis.bubble", kind: .tabless)
}

/// A feature without a tab runs like any other, but has no tab: no sidebar icon, no Open on its page, no shortcut that
/// opens its tab. Its page in Settings › Features holds its own settings.
@MainActor
struct TablessFeatureTests {
  let shell = ShellFeatureTests()

  var settings: ShellSettings {
    var settings = ShellSettings()
    settings.addedFeatures = ["home", "timer", "screentext"]
    settings.featureOrder = ["home", "screentext", "timer"]
    return settings
  }

  @Test
  func itRunsWithoutASidebarIconAndHasASettingsPage() {
    let state = ShellFeature.State(settings: settings, features: [.home, .timer, .screenText], onboarding: .finished)
    #expect(state.runningFeatures.map(\.id) == ["home", "screentext", "timer"])
    #expect(state.sidebarFeatures.map(\.id) == ["home", "timer"])
    #expect(!state.isAvailable(.feature("screentext")))
    // Its own settings are what it has to set: its page lists it in sidebar order.
    #expect(state.settingsFeatures.map(\.id) == ["home", "screentext", "timer"])
    #expect(state.hasSettingsPage("screentext"))
    #expect(state.tabShortcut("screentext") == nil)
    #expect(state.tabShortcut("timer") == .open("timer"))
  }

  /// Its page in the catalog has no Open, as there's nothing to open; Settings and Remove stay.
  @Test
  func itsCatalogPageHasNoOpen() {
    let state = ShellFeature.State(settings: settings, features: [.home, .timer, .screenText], onboarding: .finished)
    #expect(state.pageState("screentext") == .added(needsSetup: false))
    #expect(!state.pageOffersOpen("screentext"))
    #expect(state.pageOffersOpen("timer"))
    #expect(state.hasSettingsPage("screentext"))
  }

  /// No shortcut opens its tab: none is listened for at launch, nor once it is added again, and pressing one does
  /// nothing.
  @Test
  func noShortcutOpensItsTab() async {
    let asked = LockIsolated<[String]>([])
    let store = shell.makeStore(features: [.home, .timer, .screenText]) {
      $0.addedFeatures = ["home", "timer", "screentext"]
    }
    store.dependencies.hotkeyClient.presses = { hotkey in
      asked.withValue { $0.append(hotkey.name) }
      return AsyncStream { _ in }
    }
    let task = await shell.launch(store)
    await store.send(.featureHotkeyPressed("screentext"))
    #expect(shell.presented.value.isEmpty)

    await store.send(.featureRemoved("screentext")) {
      $0.settings.addedFeatures = ["home", "timer"]
      $0.removedForUndo = "screentext"
    }
    await store.send(.undoRemoveTapped) {
      $0.settings.addedFeatures = ["home", "timer", "screentext"]
      $0.removedForUndo = nil
    }
    await shell.clock.advance(by: .milliseconds(400))
    await task.cancel()
    await store.finish()
    #expect(Set(asked.value) == ["openVortex", "open-home", "open-timer"])
    #expect(shell.featureSwitches.value == ["home:true", "timer:true", "screentext:true", "screentext:false", "screentext:true"])
  }

  /// Adding it starts it, and the window still opens next on the tab it opened on: it has none of its own.
  @Test
  func addingItKeepsTheTabTheWindowOpensOn() async {
    let store = shell.makeStore(features: [.home, .timer, .screenText]) {
      $0.addedFeatures = ["home", "timer"]
      $0.seenFeatures = ["home", "timer", "screentext"]
      $0.lastTab = "feature:timer"
    }
    await shell.openByHover(store)
    await store.send(.tabSelected(.catalogPage("screentext"))) {
      $0.selectedTab = .catalogPage("screentext")
      $0.openReason = .click
    }
    await store.send(.featureAdded("screentext")) {
      $0.settings.addedFeatures = ["home", "timer", "screentext"]
    }
    #expect(shell.trials.value == ["screentext"])
    #expect(store.state.restoredTab == .feature("timer"))
    // Its page's Settings goes to its own page in Settings › Features.
    await store.send(.featureSettingsTapped("screentext")) {
      $0.selectedTab = .settings
      $0.settings.lastTab = "settings"
      $0.settingsSection = .features
      $0.settingsFeature = "screentext"
    }
    await shell.clock.advance(by: .milliseconds(400))
    await store.finish()
    #expect(shell.featureSwitches.value == ["screentext:true"])
  }

  /// Its notch indicator's ear opens the last tab, as the cutout does: there is no tab of its own to open.
  @Test
  func itsEarOpensTheLastTab() async {
    let store = shell.makeStore(features: [.home, .timer, .screenText]) {
      $0.addedFeatures = ["home", "timer", "screentext"]
      $0.lastTab = "feature:timer"
    }
    await store.send(.window(.notchClicked(feature: "screentext"))) {
      $0.openReason = .click
      $0.selectedTab = .feature("timer")
    }
  }

  /// It isn't a utility for having no tab: in the catalog, added or not, in Settings › Features and on the onboarding's
  /// Features page it stands with the features. The sidebar and the shortcuts leave it out, and Settings is the main
  /// button on its page.
  @Test
  func aTablessFeatureStandsAmongTheFeatures() {
    let all: [FeatureDescriptor] = [.home, .agents, .timer, .screenText]
    var settings = ShellSettings()
    settings.addedFeatures = ["home", "timer", "screentext"]
    var state = ShellFeature.State(settings: settings, features: all)
    #expect(state.catalogAvailable.map(\.id) == ["agents"])
    #expect(state.onboarding.choosableFeatures.map(\.id) == ["agents", "timer"])
    #expect(state.onboarding.choosableUtilities.map(\.id) == ["screentext"])

    settings.addedFeatures = all.map(\.id)
    state = ShellFeature.State(settings: settings, features: all, onboarding: .finished)
    #expect(state.catalogAdded.map(\.id) == ["agents", "timer"])
    #expect(state.catalogUtilities.map(\.id) == ["screentext"])
    #expect(state.settingsGroups.features.map(\.id) == ["home", "agents", "timer"])
    #expect(state.settingsGroups.utilities.map(\.id) == ["screentext"])
    #expect(state.sidebarFeatures.map(\.id) == ["home", "timer"])
    #expect(state.tabShortcut("agents") == nil)
    #expect(!state.pageOffersOpen("agents") && state.hasSettingsPage("agents"))
  }

  // MARK: - A card the person called for

  /// It comes out in place of the open window, which goes before the cards hear of it. Only as it comes: the window may
  /// open again while the card's feature rewrites it, and a card nobody called for closes nothing.
  @Test
  func aCardCalledForClosesTheWindow() {
    let shell = NotchCardsShellTests()
    var chats = NotchCard(id: "chats", sender: "Claude", title: "Chats", isCalledFor: true)
    shell.click(on: nil)
    shell.ask(.question("push"))
    #expect(shell.store.isOpen && shell.store.cards.isVortexOpen)
    shell.ask(.question("push"), chats)
    #expect(!shell.store.isOpen && !shell.store.cards.isVortexOpen)
    #expect(shell.store.cards.requests.map(\.id.card) == ["push", "chats"])
    // Until the card hears its answers a click on the notch may be meant for what called it.
    shell.look(after: .milliseconds(500))
    shell.click(on: nil)
    chats.title = "Three chats"
    shell.ask(.question("push"), chats)
    #expect(shell.store.isOpen)
  }

  /// A feature that doesn't run shows nothing, so it closes nothing.
  @Test
  func aCardOfAFeatureThatDoesntRunClosesNothing() {
    let shell = NotchCardsShellTests()
    shell.store.send(.featureRemoved("claude"))
    shell.click(on: nil)
    shell.ask(NotchCard(id: "chats", sender: "Claude", title: "Chats", isCalledFor: true))
    #expect(shell.store.isOpen && shell.store.cards.requests.isEmpty)
  }
}
