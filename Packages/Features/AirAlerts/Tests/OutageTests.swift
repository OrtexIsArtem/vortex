import ComposableArchitecture
import Foundation
import Testing
import VortexPlatform

@testable import FeatureAirAlerts

/// Decision 14: when siren.pp.ua stops answering, the person is told, on the tab once it has gone 30 s without a good
/// answer, and by one notification once the data is gone because of it.
@MainActor
struct OutageTests {
  /// siren.pp.ua answers at 0 s, then fails at 11 s and 31 s: the tab says so once it has gone 30 s without a good
  /// answer, counted from that answer, and no more once it answers again, at 71 s.
  @Test
  func theTabSaysHowLongSirenHasntAnswered() async {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Harness.morning), .failed)
    let store = harness.makeStore()
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    #expect(store.state.primarySilence(at: Harness.start.addingTimeInterval(45)) == nil)

    await harness.pass(11)
    #expect(store.state.primarySilence(at: Harness.start.addingTimeInterval(29)) == nil)
    #expect(store.state.primarySilence(at: Harness.start.addingTimeInterval(45)) == .seconds(45))
    // A debug build offers alerts.in.ua, and no token is saved.
    #expect(store.state.outage == .addToken)

    harness.answer(Harness.alerts, Harness.siren(Harness.morning, etag: "\"b\""))
    await harness.pass(61)
    #expect(harness.times(Harness.alerts) == [0, 11, 31, 71])
    #expect(store.state.primarySilence(at: Harness.start.addingTimeInterval(110)) == nil)
    await store.send(.stop)
  }

  /// The footer names the source of the data shown, not the one asked: siren.pp.ua's after the switch to alerts.in.ua,
  /// whose first answer fails; alerts.in.ua's once its answer shows, and still once its token is refused and siren.pp.ua
  /// is asked again.
  @Test
  func theFooterNamesTheSourceOfTheDataShown() async throws {
    let harness = Harness()
    harness.token.setValue(.success("t0k3n"))
    harness.answer(Harness.alerts, Harness.siren(Harness.morning), .failed)
    let active = try Fixture.data("alerts-in-ua-active.json")
    harness.answer(
      Harness.fallback,
      .answer(InternetResponse(status: 500)),
      .answer(InternetResponse(status: 200, body: active)),
      .answer(InternetResponse(status: 401))
    )
    let store = harness.makeStore()
    await store.send(.start)
    await harness.pass(31)
    #expect(store.state.source == .fallback && store.state.reading == .delayed)
    #expect(store.state.shownSource == .primary)

    // alerts.in.ua answers 40 s after its failure, then refuses the token 20 s later.
    await harness.pass(40)
    #expect(store.state.shownSource == .fallback)
    await harness.pass(21)
    #expect(store.state.source == .primary && store.state.reading == .live)
    #expect(store.state.shownSource == .fallback)
    await store.send(.stop)
  }

  /// The line says alerts.in.ua stands in only while its data shows, as the footer names it: not after the switch,
  /// whose first answer fails, while siren.pp.ua's data still shows; then once alerts.in.ua's does; and once its token
  /// is refused, that it can't, though its data still shows.
  @Test
  func theLineSaysAlertsInUAStandsInOnlyWhileItsDataShows() async throws {
    let harness = Harness()
    harness.token.setValue(.success("t0k3n"))
    harness.answer(Harness.alerts, Harness.siren(Harness.morning), .failed)
    let active = try Fixture.data("alerts-in-ua-active.json")
    harness.answer(
      Harness.fallback,
      .answer(InternetResponse(status: 500)),
      .answer(InternetResponse(status: 200, body: active)),
      .answer(InternetResponse(status: 401))
    )
    let store = harness.makeStore()
    await store.send(.start)
    await harness.pass(31)
    #expect(store.state.primarySilence(at: Harness.start.addingTimeInterval(31)) != nil)
    #expect(store.state.source == .fallback && store.state.shownSource == .primary)
    #expect(store.state.outage == .alone)

    await harness.pass(40)
    #expect(store.state.outage == .fallbackServes)
    await harness.pass(21)
    #expect(store.state.shownSource == .fallback)
    #expect(store.state.outage == .fallbackUnavailable)
    await store.send(.stop)
  }

  /// What the tab adds: that alerts.in.ua stands in while its data shows, can't with its token refused or unread, would
  /// with a token, or nothing while it isn't offered or none of its data shows; offline, only that, with no token hint.
  @Test
  func theTabSaysWhatStandsIn() {
    var state = AirAlertsFeature.State()
    state.offersFallback = true
    #expect(state.outage == .addToken)
    state.token = "t0k3n"
    #expect(state.outage == .alone)
    state.forcesFallback = true
    state.reading = .live
    #expect(state.outage == .alone)
    state.shownSource = .fallback
    #expect(state.outage == .fallbackServes)
    state.reading = .noData
    #expect(state.outage == .alone)
    state.forcesFallback = false
    state.tokenProblem = .refused
    #expect(state.outage == .fallbackUnavailable)
    state.token = nil
    state.tokenProblem = .unreadable
    #expect(state.outage == .fallbackUnavailable)
    state.tokenProblem = nil
    state.offersFallback = false
    #expect(state.outage == .alone)
    state.offersFallback = true
    #expect(state.outage == .addToken)
    state.isOffline = true
    #expect(state.outage == .offline)
  }

  /// siren.pp.ua fails from 11 s on, and the data turns to No data at 179 s: one notification says why, with the token's
  /// hint, and no more while it lasts. It answers again at 371 s, then fails again: a second outage, a second one.
  @Test
  func noDataBecauseOfSirenIsNotifiedOncePerOutage() async {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Harness.morning), .failed)
    let store = harness.makeStore(notifying)
    await store.send(.start)
    await store.receive(\.primaryAnswered)

    await harness.pass(178)
    #expect(store.state.reading == .delayed)
    #expect(harness.posted.value.isEmpty)
    await harness.pass(82)
    #expect(store.state.reading == .noData)
    #expect(harness.posted.value.count == 1)
    #expect(harness.posted.value.first?.hasPrefix(AirAlertsFeature.noDataNotification) == true)
    // "id title · body · hint": the hint follows what siren.pp.ua isn't doing.
    #expect(harness.posted.value.first?.components(separatedBy: " · ").count == 3)

    harness.answer(Harness.alerts, Harness.siren(Harness.morning, etag: "\"b\""), .failed)
    await harness.pass(320)
    #expect(harness.times(Harness.alerts).contains(371))
    #expect(store.state.reading == .noData)
    #expect(harness.posted.value.count == 2)
    #expect(harness.posted.value.allSatisfy { $0.hasPrefix(AirAlertsFeature.noDataNotification) })
    await store.send(.stop)
  }

  /// With the person's token, alerts.in.ua stands in from 30 s, and fails too: the notification has no hint, and the
  /// tab's line no "data from alerts.in.ua", as none of its data shows.
  @Test
  func noDataWithATokenHasNoHint() async {
    let harness = Harness()
    harness.token.setValue(.success("t0k3n"))
    harness.answer(Harness.alerts, Harness.siren(Harness.morning), .failed)
    let store = harness.makeStore(notifying)
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    await harness.pass(200)
    #expect(store.state.source == .fallback)
    #expect(store.state.outage == .alone)
    #expect(harness.posted.value.count == 1)
    // "id title · body", no hint.
    #expect(harness.posted.value.first?.components(separatedBy: " · ").count == 2)
    await store.send(.stop)
  }

  /// The Mac sleeps ten minutes, the data gone by the wake, and wakes with no connection yet. It is offline since the
  /// wake, not since before the sleep: nothing is said until 30 s after the wake, and then that there's no internet.
  @Test
  func aSleepIsNoSilence() async {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Harness.morning), .offline)
    let store = harness.makeStore(notifying)
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    harness.power(.willSleep)
    await store.receive(\.power)
    await harness.pass(600)
    harness.power(.didWake)
    await store.receive(\.power)
    #expect(store.state.reading == .noData)

    await harness.pass(4)
    #expect(harness.times(Harness.alerts) == [0, 603])
    #expect(store.state.primarySilence(at: Harness.start.addingTimeInterval(604)) == nil)
    #expect(harness.posted.value.isEmpty)
    // Asked again at 623 s and 663 s: 63 s since the wake, the notification, "id title · body", with no hint.
    await harness.pass(60)
    #expect(harness.posted.value.count == 1)
    #expect(store.state.outage == .offline)
    #expect(harness.posted.value.first?.components(separatedBy: " · ").count == 2)
    await store.send(.stop)
  }

  /// The Mac loses its connection, as in a blackout: no source is to blame. 30 s on, the tab's line says there's no
  /// internet, with no token hint; the data runs out, and the notification says so too, with no word on siren.pp.ua.
  @Test
  func noConnectionBlamesNoSource() async {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Harness.morning), .offline)
    let store = harness.makeStore(notifying)
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    await harness.pass(31)
    #expect(store.state.primarySilence(at: Harness.start.addingTimeInterval(31)) != nil)
    #expect(store.state.outage == .offline)

    await harness.pass(169)
    #expect(store.state.reading == .noData)
    #expect(harness.posted.value.count == 1)
    // "id title · body": no hint, and siren.pp.ua isn't named.
    #expect(harness.posted.value.first?.components(separatedBy: " · ").count == 2)
    #expect(harness.posted.value.first?.contains("siren.pp.ua") == false)
    await store.send(.stop)
  }

  /// With no hromada chosen, nothing shows the alerts once the tab closes, so siren.pp.ua is asked no more: the data
  /// that then runs out is no news, though siren.pp.ua's last answer failed.
  @Test
  func noDataBecauseNothingAsksIsNoNews() async {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Harness.morning), .failed)
    let store = harness.makeStore {
      $0.$settings.withLock {
        $0.hromada = nil
        $0.notifies = true
      }
    }
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    await harness.pass(12)
    await store.send(.viewHidden)
    #expect(!store.state.isShown)
    await harness.pass(200)
    #expect(store.state.reading == .noData)
    #expect(harness.times(Harness.alerts) == [0, 11])
    #expect(harness.posted.value.isEmpty)
    await store.send(.stop)
  }

  /// Notifications on.
  private func notifying(_ state: inout AirAlertsFeature.State) {
    state.$settings.withLock { $0.notifies = true }
  }
}
