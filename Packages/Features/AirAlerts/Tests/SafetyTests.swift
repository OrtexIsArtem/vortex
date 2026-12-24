import ComposableArchitecture
import Foundation
import Testing
import VortexCore
import VortexPlatform

@testable import FeatureAirAlerts

/// Spec B's safety rule in a run: stale or missing data never reads as "no alert", and never ends one.
@MainActor
struct SafetyTests {
  @Test
  func snapshotAgeOver60sIsNeverLive() async {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Harness.morning, age: 61), Harness.notModified(age: 70))
    let store = harness.makeStore()
    await store.send(.start)
    await store.receive(\.answered)
    #expect(store.state.reading == .delayed)
    // Poltava keeps its alert, as last known; Lviv has none in it, yet old data never says so.
    #expect(store.state.areaStatus?.air == .alert(.yellow))
    let lviv = store.state.snapshot?.status(of: "845", in: Fixture.regions, reading: store.state.reading, at: store.state.now)
    #expect(lviv?.air == .unknown)
    await harness.pass(12)
    #expect(store.state.reading == .delayed)
    await store.send(.stop)
  }

  @Test
  func losingTheNetworkDuringAnAlertNeverEndsIt() async {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Harness.morning), .offline)
    let store = harness.makeStore {
      $0.$settings.withLock {
        $0.showsInNotch = true
        $0.notifies = true
      }
    }
    @Shared(.notchIndicators) var indicators
    await store.send(.start)
    await store.receive(\.answered)
    #expect(store.state.reading == .live)
    #expect(indicators[AirAlertsFeature.id]?.tint == AirLevel.yellow.colorValue)

    // A minute offline, Delayed: the alert as last known, with its time.
    await harness.pass(60)
    #expect(store.state.reading == .delayed)
    #expect(indicators[AirAlertsFeature.id]?.leading == [.symbol("megaphone.fill")])
    #expect(indicators[AirAlertsFeature.id]?.trailing.isEmpty == false)
    #expect(indicators[AirAlertsFeature.id]?.trailing != [.text("?")])

    // Five minutes offline, No data: the alert stays in the notch, with a question mark. Nothing ends; a notification
    // says only that the data is gone.
    await harness.pass(240)
    #expect(store.state.reading == .noData)
    #expect(store.state.areaStatus?.air == .unknown)
    #expect(harness.posted.value.count == 1)
    #expect(harness.posted.value.first?.hasPrefix(AirAlertsFeature.noDataNotification) == true)
    #expect(store.state.endFlashes == 0)
    #expect(indicators[AirAlertsFeature.id]?.leading == [.symbol("megaphone.fill")])
    #expect(indicators[AirAlertsFeature.id]?.trailing == [.text("?")])
    #expect(indicators[AirAlertsFeature.id]?.tint == AirLevel.yellow.colorValue)
    await store.send(.stop)
  }

  /// Freshness goes by age only: a failure 5 s after a good answer leaves it Live. At 31 s the data is late, and a calm
  /// hromada shows a grey question mark in the notch, never "no alert".
  @Test
  func aFailureLeavesLiveAndLateDataAsksInTheNotch() async {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Harness.calm), .failed)
    let store = harness.makeStore { $0.$settings.withLock { $0.showsInNotch = true } }
    @Shared(.notchIndicators) var indicators
    await store.send(.start)
    await store.receive(\.answered)
    #expect(indicators[AirAlertsFeature.id]?.leading == [])

    await harness.pass(5)
    await store.send(.answered(.failed))
    #expect(store.state.reading == .live)
    #expect(indicators[AirAlertsFeature.id]?.leading == [])

    await harness.pass(26)
    #expect(store.state.reading == .delayed)
    #expect(indicators[AirAlertsFeature.id]?.leading == [.symbol("megaphone")])
    #expect(indicators[AirAlertsFeature.id]?.trailing == [.text("?")])
    #expect(indicators[AirAlertsFeature.id]?.tint == nil)
    await store.send(.stop)
  }

  /// siren.pp.ua tells its snapshot's age in every answer, 304s included (captured on 2026-12-02): an answer without it is
  /// never good, so a feed that stops telling it is never Live and ends in No data.
  @Test
  func anAnswerWithoutSnapshotAgeIsNeverLive() async {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Harness.morning), .answer(InternetResponse(status: 304)))
    let store = harness.makeStore()
    await store.send(.start)
    await store.receive(\.answered)
    #expect(store.state.reading == .live)
    await harness.pass(31)
    #expect(store.state.reading == .delayed)
    await harness.pass(150)
    #expect(store.state.reading == .noData)
    await store.send(.stop)

    // A full answer without it shows nothing.
    let other = Harness()
    other.answer(Harness.alerts, .answer(InternetResponse(status: 200, headers: ["ETag": "\"a\""], body: Harness.morning)))
    let next = other.makeStore()
    await next.send(.start)
    await next.receive(\.answered)
    #expect(next.state.snapshot == nil)
    #expect(next.state.reading == .noData)
    await next.send(.stop)
  }

  /// The nginx in front of siren.pp.ua serves its cached answer marked `X-Cache-Status: STALE` when siren.pp.ua fails,
  /// with the snapshot age it had then: such an answer is never good, so a feed served stale ends in No data.
  @Test
  func anAnswerServedStaleIsNeverGood() async {
    let harness = Harness()
    let stale = ["ETag": "\"a\"", "X-Snapshot-Age": "1", "X-Cache-Status": "STALE"]
    harness.answer(Harness.alerts, Harness.siren(Harness.morning), .answer(InternetResponse(status: 304, headers: stale)))
    let store = harness.makeStore()
    await store.send(.start)
    await store.receive(\.answered)
    #expect(store.state.reading == .live)
    await harness.pass(31)
    #expect(store.state.reading == .delayed)
    await harness.pass(150)
    #expect(store.state.reading == .noData)
    await store.send(.stop)

    // A full answer served stale shows nothing.
    let other = Harness()
    other.answer(Harness.alerts, .answer(InternetResponse(status: 200, headers: stale, body: Harness.morning)))
    let next = other.makeStore()
    await next.send(.start)
    await next.receive(\.answered)
    #expect(next.state.snapshot == nil)
    #expect(next.state.reading == .noData)
    await next.send(.stop)
  }

  /// Live with Poltava raion's alert, from a snapshot 2 s old; then a calm answer from a snapshot 90 s old, taken before
  /// the one shown. It never replaces it and counts as a failure: the alert stays, the data only ages, and siren.pp.ua is
  /// asked again after a doubled wait. "Updated … ago" counts from when the data shown was taken: its receipt less its
  /// snapshot's age.
  @Test
  func aSnapshotOlderThanTheOneShownNeverReplacesIt() async {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Harness.morning, age: 2), Harness.siren(Harness.calm, etag: "\"b\"", age: 90))
    let store = harness.makeStore()
    await store.send(.start)
    await store.receive(\.answered)
    #expect(store.state.updatedAt == Harness.start.addingTimeInterval(-2))

    await harness.pass(11)
    #expect(store.state.snapshot == Fixture.siren)
    #expect(store.state.reading == .live)
    #expect(store.state.areaStatus?.air == .alert(.yellow))
    #expect(store.state.updatedAt == Harness.start.addingTimeInterval(-2))
    await harness.pass(20)
    #expect(harness.times(Harness.alerts) == [0, 11, 31])
    await store.send(.stop)
  }

  /// siren.pp.ua lags: its snapshot with the alert is 55 s old, still live; the next, calm, is 61 s old, late. The alert
  /// is Poltava raion's, or Crimea's since 2022, whose end is the all clear too, as the status shows it. The cases run
  /// one after the other: they share the notch indicators.
  @Test(.serialized, arguments: [false, true])
  func endIsPostedOnlyFromALiveSnapshot(crimea: Bool) async {
    let harness = Harness()
    let alert = crimea ? Fixture.siren([("9999", "AIR", ["Red"], "2022-12-10T22:22:00Z")]) : Harness.morning
    harness.answer(
      Harness.alerts,
      Harness.siren(alert, age: 55),
      Harness.siren(Harness.calm, etag: "\"b\"", age: 61),
      Harness.siren(Harness.calm, etag: "\"c\"")
    )
    let store = harness.makeStore {
      $0.$settings.withLock {
        $0.showsInNotch = true
        $0.notifies = true
        if crimea { $0.area = "9999" }
      }
    }
    @Shared(.notchIndicators) var indicators
    await store.send(.start)
    await store.receive(\.answered)

    // A calm answer whose data is a minute old ends nothing: the alert stays in the notch.
    await harness.pass(11)
    #expect(store.state.reading == .delayed)
    #expect(harness.posted.value.isEmpty)
    #expect(store.state.endFlashes == 0)
    #expect(indicators[AirAlertsFeature.id]?.tint == (crimea ? AirLevel.longRunning : .yellow).colorValue)

    // A live calm answer does: the notification, and one green flash.
    await harness.pass(11)
    #expect(store.state.reading == .live)
    #expect(harness.posted.value.count == 1)
    #expect(harness.posted.value.first?.hasPrefix(AirAlertsFeature.endNotification) == true)
    #expect(store.state.endFlashes == 1)
    #expect(indicators[AirAlertsFeature.id]?.flashColor == AirAlertsFeature.allClear)
    #expect(indicators[AirAlertsFeature.id]?.leading == [])
    await store.send(.stop)
  }

  /// The first answer only tells what is seen; a new alert after it alarms the notch and notifies, with its level.
  @Test
  func aNewAlertOverTheAreaAlarmsAndNotifies() async {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Harness.calm), Harness.siren(Harness.morning, etag: "\"b\""))
    let store = harness.makeStore {
      $0.$settings.withLock {
        $0.showsInNotch = true
        $0.notifies = true
      }
    }
    @Shared(.notchIndicators) var indicators
    await store.send(.start)
    await store.receive(\.answered)
    #expect(harness.posted.value.isEmpty)
    #expect(indicators[AirAlertsFeature.id]?.alarm == nil)

    await harness.pass(11)
    #expect(harness.posted.value.count == 1)
    #expect(harness.posted.value.first?.hasPrefix(AirAlertsFeature.startNotification) == true)
    #expect(indicators[AirAlertsFeature.id]?.alarm == store.state.alarms)
    #expect(indicators[AirAlertsFeature.id]?.flashColor == AirLevel.yellow.colorValue)
    #expect(indicators[AirAlertsFeature.id]?.leading == [.symbol("megaphone.fill")])
    await store.send(.stop)
  }

  // MARK: - An air alert on a region the tree lacks, as after a renumbering, may be over any place

  /// siren.pp.ua gives Poltava raion, 109, the number 9109 while a red alert runs over it, and the list that has it comes at
  /// once or can't be had. Until it is read, the hromada and the map read unknown, never calm, the notch keeps the alert,
  /// and nothing ends; with it, the alert may be posted once more. The all clear comes with the alert's own end alone. The
  /// cases run one after the other: they share the notch indicators.
  @Test(.serialized, arguments: [true, false])
  func aRenumberedAlertEndsOnlyWithItsOwnEnd(theListComes: Bool) async throws {
    let harness = Harness()
    let list = theListComes ? InternetResponse(status: 200, body: try Fixture.list(renumbering: ("109", "9109"))) : InternetResponse(status: 503)
    harness.answer(Harness.alerts, red("109"), red("9109"), Harness.notModified())
    harness.answer(Harness.regions, .answer(list))
    let store = harness.makeStore(watching)
    @Shared(.notchIndicators) var indicators
    await store.send(.start)
    await store.receive(\.answered)
    #expect(store.state.areaStatus?.air == .alert(.red))

    await harness.clock.advance(by: .seconds(11))
    await store.receive(\.answered)
    #expect(store.state.reading == .delayed)
    #expect(store.state.areaStatus?.air == .unknown && store.state.areas.values.allSatisfy { $0 == .unknown })
    if theListComes {
      await store.receive(\.regionsRead, timeout: .seconds(60))
      #expect(store.state.reading == .live && store.state.areaStatus?.air == .alert(.red))
    }
    #expect(indicators[AirAlertsFeature.id]?.leading == [.symbol("megaphone.fill")])
    await harness.pass(33)
    #expect(store.state.areaStatus?.air == (theListComes ? .alert(.red) : .unknown))
    #expect(indicators[AirAlertsFeature.id]?.leading == [.symbol("megaphone.fill")])
    #expect(told(harness) == (theListComes ? [AirAlertsFeature.startNotification] : []) && store.state.endFlashes == 0)

    harness.answer(Harness.alerts, Harness.siren(Harness.calm))
    await harness.pass(22)
    #expect(store.state.reading == .live && store.state.areaStatus?.air == .calm)
    #expect(told(harness).last == AirAlertsFeature.endNotification && store.state.endFlashes == 1)
    await store.send(.stop)
  }

  /// The new list is in before the alerts take its number: the alert on 109, which it lacks, reads unknown at once, not
  /// only with the next answer, and nothing ends.
  @Test
  func aListAheadOfTheAlertsEndsNothing() async throws {
    let harness = Harness()
    harness.answer(Harness.alerts, red("109"), Harness.notModified())
    harness.answer(Harness.regions, .answer(InternetResponse(status: 200, body: try Fixture.list(renumbering: ("109", "9109")))))
    let store = harness.makeStore {
      watching(&$0)
      $0.$regionsCheck.withLock { $0 = nil }
    }
    @Shared(.notchIndicators) var indicators
    await store.send(.start)
    await store.receive(\.answered)
    await harness.clock.advance()
    await store.receive(\.regionsRead, timeout: .seconds(60))
    for _ in 0..<2 {
      #expect(store.state.areaStatus?.air == .unknown)
      #expect(indicators[AirAlertsFeature.id]?.trailing == [.text("?")])
      await harness.pass(22)
    }
    #expect(harness.posted.value.isEmpty && store.state.endFlashes == 0)
    await store.send(.stop)
  }

  /// Vortex starts while Poltava raion's red alert is listed as 9109, and the list can't be had: the hromada and the map
  /// read unknown and the notch asks, never "no alert", for as long as the data says so.
  @Test
  func aStartOnARenumberedAlertNeverReadsAsNoAlert() async {
    let harness = Harness()
    harness.answer(Harness.alerts, red("9109"), Harness.notModified())
    harness.answer(Harness.regions, .answer(InternetResponse(status: 503)))
    let store = harness.makeStore(watching)
    @Shared(.notchIndicators) var indicators
    await store.send(.start)
    await store.receive(\.answered)
    for _ in 0..<2 {
      #expect(store.state.areaStatus?.air == .unknown && store.state.areas.values.allSatisfy { $0 == .unknown })
      #expect(indicators[AirAlertsFeature.id]?.leading == [.symbol("megaphone")])
      #expect(indicators[AirAlertsFeature.id]?.trailing == [.text("?")])
      await harness.pass(60)
    }
    #expect(harness.posted.value.isEmpty)
    await store.send(.stop)
  }

  /// Meanwhile an alert that starts on a region the tree has is told as ever: Poltava raion's is posted, alarms the notch and
  /// reads as last known. It ends once the data names no unknown region, not before.
  @Test
  func anAlertOnAKnownRegionStartsWhileAnotherIsUnknown() async {
    let harness = Harness()
    harness.answer(Harness.alerts, red("9124"), red("9124", "109"), red("9124"), Harness.siren(Harness.calm))
    harness.answer(Harness.regions, .answer(InternetResponse(status: 503)))
    let store = harness.makeStore(watching)
    @Shared(.notchIndicators) var indicators
    await store.send(.start)
    await store.receive(\.answered)
    #expect(store.state.areaStatus?.air == .unknown)

    await harness.pass(11)
    #expect(store.state.reading == .delayed && store.state.areaStatus?.air == .alert(.red))
    #expect(told(harness) == [AirAlertsFeature.startNotification])
    #expect(store.state.alarms == 1 && indicators[AirAlertsFeature.id]?.alarm == 1)
    await harness.pass(11)
    #expect(store.state.areaStatus?.air == .unknown && store.state.endFlashes == 0)
    #expect(indicators[AirAlertsFeature.id]?.leading == [.symbol("megaphone.fill")])
    #expect(indicators[AirAlertsFeature.id]?.trailing == [.text("?")])
    await harness.pass(11)
    #expect(store.state.areaStatus?.air == .calm)
    #expect(told(harness) == [AirAlertsFeature.startNotification, AirAlertsFeature.endNotification])
    await store.send(.stop)
  }

  /// siren.pp.ua's answer with a red air alert on each of these regions since 10:15.
  private func red(_ regions: RegionID...) -> Outcome {
    Harness.siren(Fixture.siren(regions.map { ($0, "AIR", ["Red"], "2026-12-02T10:15:00Z") }))
  }

  /// The notch and notifications on, and the list of regions checked just now: only an unknown region asks for it.
  private func watching(_ state: inout AirAlertsFeature.State) {
    state.$settings.withLock {
      $0.showsInNotch = true
      $0.notifies = true
    }
    state.$regionsCheck.withLock { $0 = RegionsCheck(etag: "\"r\"", checkedAt: Harness.start) }
  }

  /// The notifications posted, by their ids.
  private func told(_ harness: Harness) -> [String] {
    harness.posted.value.map { String($0.prefix { $0 != " " }) }
  }
}
