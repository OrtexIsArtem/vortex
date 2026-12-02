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

    // Allowed already: turning it on asks nothing.
    $statuses.withLock { $0[.notifications] = .granted }
    await store.send(.notificationsSwitched(true))
    await harness.pass(1)
    #expect(harness.pages.value == [.notifications])
    #expect(AirAlertsModule.permissionNeeds.map(\.isOptional) == [true])
    await store.send(.stop)
  }
}
