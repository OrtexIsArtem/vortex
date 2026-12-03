import ComposableArchitecture
import Foundation
import Testing
import VortexCore
import VortexPlatform

@testable import FeatureAirAlerts

/// Spec B's notch and notifications: both settings, both off until the person turns them on.
@MainActor
struct NotchTests {
  @Test
  func notchIndicatorOnlyWhenTheSwitchIsOnWithPriority25() async {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Harness.morning), Harness.notModified())
    let store = harness.makeStore()
    @Shared(.notchIndicators) var indicators
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    #expect(indicators[AirAlertsFeature.id] == nil)

    await store.send(.notchSwitched(true))
    let indicator = indicators[AirAlertsFeature.id]
    #expect(indicator?.priority == 25)
    #expect(indicator?.leading == [.symbol("megaphone.fill")])
    #expect(indicator?.tint == AirLevel.yellow.colorValue)
    // Poltava raion's alert began at 10:15:22; it is 10:16: under a minute.
    #expect(indicator?.trailing.count == 1)

    await store.send(.notchSwitched(false))
    #expect(indicators[AirAlertsFeature.id] == nil)
    await store.send(.stop)
  }

  /// A saved hromada the region tree no longer has, as after a renumbering, can't be told about: while the notch or
  /// notifications are on, the notch shows the grey question mark, never nothing, which would read as "no alert"; the
  /// settings ask to choose it again.
  @Test
  func aHromadaTheTreeNoLongerHasAsksInTheNotch() async {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Harness.calm))
    let store = harness.makeStore { $0.$settings.withLock { $0.hromada = "99999" } }
    @Shared(.notchIndicators) var indicators
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    #expect(store.state.hromadaIsGone)
    #expect(indicators[AirAlertsFeature.id] == nil)

    for (notch, notify) in [(true, false), (false, true)] {
      await store.send(.notchSwitched(notch))
      await store.send(.notificationsSwitched(notify))
      #expect(indicators[AirAlertsFeature.id]?.leading == [.symbol("megaphone")])
      #expect(indicators[AirAlertsFeature.id]?.trailing == [.text("?")])
      #expect(indicators[AirAlertsFeature.id]?.tint == nil)
    }
    await store.send(.notificationsSwitched(false))
    #expect(indicators[AirAlertsFeature.id] == nil)

    // Chosen again, with the notch on: the hromada's own indicator, calm in live data, with no ears.
    await store.send(.notchSwitched(true))
    await store.send(.hromadaChosen("1060"))
    #expect(!store.state.hromadaIsGone)
    #expect(indicators[AirAlertsFeature.id]?.leading == [])
    await store.send(.stop)
  }

  /// Every duration is written one way, so an hour reads alike everywhere, "12 hr 46 min", «12 год 46 хв»: the notch
  /// as the tab's card and list, and an alert of a day or more, "24 hr+", in the same words. The cases run one after
  /// the other: they share the notch indicators.
  @Test(.serialized, arguments: [("2026-12-01T21:30:00Z", false), ("2026-11-30T10:00:00Z", true)])
  func theNotchWritesDurationsAsTheTabDoes(since: String, isLongRunning: Bool) async {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Fixture.siren([("109", "AIR", ["Red"], since)])))
    let store = harness.makeStore { $0.$settings.withLock { $0.showsInNotch = true } }
    @Shared(.notchIndicators) var indicators
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    // 12 h 46 min before 10:16; or two days, which read as a day and more.
    let text = isLongRunning ? Duration.seconds(24 * 60 * 60).alertText : Duration.seconds(12 * 60 * 60 + 46 * 60).alertText
    #expect(text.hasSuffix("+") == isLongRunning)
    #expect(indicators[AirAlertsFeature.id]?.trailing == [.text(text)])
    await store.send(.stop)
  }

  /// A line never ends between a number and its unit, as «1 / год 12 хв» did on a Small widget: a non-breaking space
  /// joins them in whatever language, and a plain one still parts the units.
  @Test
  func aNumberKeepsToItsUnit() {
    let durations = [Duration.seconds(45), .seconds(72 * 60), .seconds(25 * 60 * 60)]
    for text in durations.flatMap({ [$0.alertText, $0.ageText] }) {
      #expect(text.contains("\u{A0}") && text.firstMatch(of: /\d[ ]/) == nil, "\(text)")
    }
    #expect(Duration.seconds(72 * 60).alertText.split(separator: " ").count == 2)
  }

  @Test
  func notificationsAskThePermissionOnlyWhenTurnedOn() async {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Harness.morning))
    let store = harness.makeStore()
    @Shared(.permissionStatuses) var statuses
    $statuses.withLock { $0[.notifications] = .notGranted }

    await store.send(.start)
    await store.receive(\.primaryAnswered)
    #expect(harness.pages.value.isEmpty)

    await store.send(.notificationsSwitched(true))
    await store.send(.notificationsSwitched(false))
    await harness.pass(1)
    #expect(harness.pages.value == [.notifications])

    // Allowed already, now or from the next launch, as the row's switch shows: turning it on asks nothing.
    for status in [PermissionStatus.granted, .grantedAfterRestart] {
      $statuses.withLock { $0[.notifications] = status }
      await store.send(.notificationsSwitched(false))
      await store.send(.notificationsSwitched(true))
    }
    await harness.pass(1)
    #expect(harness.pages.value == [.notifications])
    #expect(AirAlertsModule.permissionNeeds.map(\.isOptional) == [true])
    await store.send(.stop)
  }
}
