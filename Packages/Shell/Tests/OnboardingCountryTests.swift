import ComposableArchitecture
import Foundation
import Testing
import VortexCore

@testable import VortexShell

extension Locale {
  /// macOS's region: Ukraine, in Ukrainian and in English, and the United States.
  static let ukUA = Locale(identifier: "uk_UA")
  static let enUA = Locale(identifier: "en_UA")
  static let enUS = Locale(identifier: "en_US")
}

extension TimeZone {
  static let kyiv = TimeZone(identifier: "Europe/Kyiv")!
  /// Kyiv's old name, which a Mac set up before 2022 may still report.
  static let kiev = TimeZone(identifier: "Europe/Kiev")!
  static let newYork = TimeZone(identifier: "America/New_York")!
}

/// The onboarding's Features page on a Mac in a country some features are made for (`FeatureDescriptor.country`): those
/// features come first under the country's label, those that go online too, checked as the onboarding comes to the page
/// while the features aren't chosen yet; the others follow under "For everyone", without one that goes online. On any
/// other Mac the page stays as it was.
@MainActor
struct OnboardingCountryTests {
  let onboarding = ShellOnboardingTests()

  /// Air Alerts as it declares itself: its notifications optional, so never asked for by the onboarding.
  static let alerts: FeatureDescriptor = {
    var alerts = FeatureDescriptor.alerts
    alerts.permissionNeeds = [PermissionNeed(.notifications, reason: "Tells you when an alert starts.", isOptional: true)]
    return alerts
  }()

  /// A feature for a second country, to show that the region wins over the time zone.
  static let polish = FeatureDescriptor(
    id: "polish", title: "Polish", symbol: "p.circle",
    country: Country(code: "PL", timeZones: ["Europe/Warsaw"], label: "For Poland")
  )

  /// Built in, recommended, not recommended, the two that go online for Ukraine, and a utility.
  static let all: [FeatureDescriptor] = [.home, .timer, .secrets, alerts, .outages, .cleaning]

  /// Features that go online but aren't made for Ukraine: one for a second country, one for everyone.
  static let onlineElsewhere = [
    FeatureDescriptor(
      id: "polishalerts", title: "Polish Alerts", symbol: "p.square", internetAccess: alerts.internetAccess,
      country: polish.country
    ),
    FeatureDescriptor(id: "weather", title: "Weather", symbol: "cloud.sun", internetAccess: alerts.internetAccess),
  ]

  /// A fresh install's state, on a Mac with this region and time zone.
  func freshInstall(_ locale: Locale, _ timeZone: TimeZone, features: [FeatureDescriptor] = Self.all) -> ShellFeature.State {
    var settings = ShellSettings()
    settings.settleAddedFeatures(all: features, isFreshInstall: true)
    return ShellFeature.State(settings: settings, features: features, locale: locale, timeZone: timeZone)
  }

  /// An onboarding on Welcome, on a Mac with this region and time zone: a fresh install's, its features not chosen yet,
  /// unless `featuresChosen`. Of Timer and Keys, made for everyone, only Timer is checked.
  func welcome(_ locale: Locale, _ timeZone: TimeZone, featuresChosen: Bool = false) async -> TestStoreOf<ShellFeature> {
    let store = onboarding.makeStore(
      progress: OnboardingProgress(),
      disabled: ["secrets", "airalerts", "outages"],
      statuses: nil,
      features: [.home, .timer, .secrets, Self.alerts, .outages],
      featuresChosen: featuresChosen,
      locale: locale,
      timeZone: timeZone
    )
    await onboarding.launch(store, OnboardingNeeds.allOff)
    #expect(store.state.onboarding.page == .welcome)
    return store
  }

  // MARK: - Where the Mac is

  /// macOS's region places the Mac in a country, in any language and whatever its time zone; with features made for two
  /// countries, the region's wins over the time zone's.
  @Test
  func theRegionPlacesTheMacInTheCountry() {
    #expect(freshInstall(.ukUA, .newYork).macCountry?.code == "UA")
    #expect(freshInstall(.enUA, .newYork).macCountry?.code == "UA")
    #expect(freshInstall(Locale(identifier: "pl_PL"), .kyiv, features: Self.all + [Self.polish]).macCountry?.code == "PL")
  }

  /// So does a time zone the country lists, its old name too, whatever the region.
  @Test
  func theTimeZonePlacesTheMacInTheCountry() {
    #expect(freshInstall(.enUS, .kyiv).macCountry?.code == "UA")
    #expect(freshInstall(.enUS, .kiev).macCountry?.code == "UA")
  }

  /// With neither, the Mac is in no country; nor is it in one no feature is made for.
  @Test
  func neitherPlacesTheMacInNoCountry() {
    #expect(freshInstall(.enUS, .newYork).macCountry == nil)
    #expect(freshInstall(.ukUA, .kyiv, features: [.home, .timer, .cleaning]).macCountry == nil)
  }

  // MARK: - The page

  /// In Ukraine its two features come first, though they go online, then the other features, then the utilities; the
  /// footer counts all of them.
  @Test
  func theCountrysFeaturesComeFirstThenTheOthersThenTheUtilities() {
    let page = freshInstall(.ukUA, .kyiv).onboarding
    #expect(page.macCountry == .ukraine)
    #expect(page.countryFeatures.map(\.id) == ["airalerts", "outages"])
    #expect(page.choosableFeatures.map(\.id) == ["timer", "secrets"])
    #expect(page.choosableUtilities.map(\.id) == ["keyboard"])
    #expect(page.choosable.count == 5)
  }

  /// In Ukraine a feature that goes online but is made for another country, or for none, stays off the page: only its
  /// catalog page adds it.
  @Test
  func aFeatureThatGoesOnlineForAnotherCountryOrForNoneStaysOff() {
    let page = freshInstall(.ukUA, .kyiv, features: Self.all + Self.onlineElsewhere).onboarding
    #expect(page.macCountry == .ukraine)
    #expect(page.choosable.map(\.id) == ["timer", "secrets", "airalerts", "outages", "keyboard"])
  }

  /// Elsewhere the page stays as it was: no feature that goes online and no country's group, the features without a
  /// header, then the utilities, the recommended ones checked.
  @Test
  func elsewhereThePageStaysAsItWas() {
    let page = freshInstall(.enUS, .newYork).onboarding
    #expect(page.choosable.map(\.id) == ["timer", "secrets", "keyboard"])
    #expect(page.countryFeatures.isEmpty)
    #expect(page.choosableFeatures.map(\.id) == ["timer", "secrets"])
    #expect(page.choosableUtilities.map(\.id) == ["keyboard"])
    #expect(page.chosen == ["timer", "keyboard"])
  }

  /// A row names Internet for a feature that goes online, after the permissions it needs, never an optional one; a
  /// feature that never goes online names no Internet.
  @Test
  func onlyAFeatureThatGoesOnlineNamesTheInternet() {
    #expect(Self.alerts.choiceNeeds.map(\.key) == ["Internet"])
    var needy = FeatureDescriptor.outages
    needy.permissionNeeds = [PermissionNeed(.screenRecording, reason: "Reads the screen."), Self.alerts.permissionNeeds[0]]
    #expect(needy.choiceNeeds.map(\.key) == ["Screen Recording", "Internet"])
    #expect(OnboardingNeeds.timer.choiceNeeds.map(\.key) == ["Notifications"])
    #expect(FeatureDescriptor.timer.choiceNeeds.isEmpty)
  }

  // MARK: - Checked as the page first shows

  /// A fresh install in Ukraine: coming to the page checks the country's features and no other, so Keys stays
  /// unchecked; nothing starts them or lets them online before the user leaves the page; Next starts them with the
  /// others, each after its hosts. Air Alerts' notifications stay optional: the next pages don't ask for them.
  @Test
  func comingToThePageChecksTheCountrysFeatures() async {
    let gate = CallLog()
    let store = await welcome(.ukUA, .kyiv)
    store.dependencies.internetGate.allow = { id, hosts in gate.record("\(id): \(hosts == nil ? "revoke" : "allow")") }
    #expect(store.state.onboarding.chosen == ["timer"])
    await store.send(.onboarding(.getStartedTapped))
    #expect(store.state.onboarding.page == .features)
    #expect(store.state.onboarding.choosableFeatures.map(\.id) == ["timer", "secrets"])
    #expect(!store.state.onboarding.chosen.contains("secrets"))
    #expect(store.state.settings.addedFeatures == ["home", "timer", "airalerts", "outages"])
    #expect(store.state.onboarding.chosen == ["timer", "airalerts", "outages"])
    #expect(store.state.onboarding.catalog.asked.isEmpty)
    #expect(store.state.runningFeatures.map(\.id) == ["home"])
    await onboarding.clock.advance(by: .milliseconds(300))
    await store.send(.onboarding(.nextTapped))
    #expect(store.state.runningFeatures.map(\.id) == ["home", "timer", "airalerts", "outages"])
    #expect(await gate.next() == "airalerts: allow")
    #expect(await gate.next() == "outages: allow")
  }

  /// One the user unchecks there is removed, as any feature, and never goes online.
  @Test
  func anUncheckedOneNeverStarts() async {
    let gate = CallLog()
    let store = await welcome(.enUS, .kiev)
    store.dependencies.internetGate.allow = { id, hosts in gate.record("\(id): \(hosts == nil ? "revoke" : "allow")") }
    await store.send(.onboarding(.getStartedTapped))
    await store.send(.onboarding(.featureToggled("airalerts")))
    #expect(store.state.onboarding.chosen == ["timer", "outages"])
    await onboarding.clock.advance(by: .milliseconds(300))
    await store.send(.onboarding(.nextTapped))
    #expect(store.state.runningFeatures.map(\.id) == ["home", "timer", "outages"])
    #expect(await gate.next() == "outages: allow")
    #expect(gate.untaken.isEmpty)
  }

  /// Closing the onboarding before the page chooses the features as they are: the country's, which the user never saw
  /// there, stay out.
  @Test
  func closingBeforeThePageAddsNoneOfThem() async {
    let store = await welcome(.ukUA, .kyiv)
    await store.send(.onboarding(.closeTapped))
    #expect(store.state.settings.featuresChosen)
    #expect(store.state.settings.addedFeatures == ["home", "timer"])
    #expect(store.state.runningFeatures.map(\.id) == ["home", "timer"])
  }

  /// An install whose features run already, as one updated from a release before the onboarding, comes to the page with
  /// the country's features unchecked: checked, they would start at once, before the user leaves it.
  @Test
  func anInstallWhoseFeaturesRunGetsThemUnchecked() async {
    let store = await welcome(.ukUA, .kyiv, featuresChosen: true)
    await store.send(.onboarding(.getStartedTapped))
    #expect(store.state.onboarding.countryFeatures.map(\.id) == ["airalerts", "outages"])
    #expect(store.state.onboarding.chosen == ["timer"])
    #expect(store.state.runningFeatures.map(\.id) == ["home", "timer"])
  }

  /// Elsewhere coming to the page checks nothing more, and offers no feature that goes online.
  @Test
  func elsewhereComingToThePageChecksNothing() async {
    let store = await welcome(.enUS, .newYork)
    await store.send(.onboarding(.getStartedTapped))
    #expect(store.state.onboarding.page == .features)
    #expect(store.state.onboarding.choosable.map(\.id) == ["timer", "secrets"])
    #expect(store.state.settings.addedFeatures == ["home", "timer"])
  }
}
