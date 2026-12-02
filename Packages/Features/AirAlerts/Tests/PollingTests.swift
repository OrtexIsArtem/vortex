import ComposableArchitecture
import Foundation
import Testing
import VortexPlatform

@testable import FeatureAirAlerts

/// Spec B's network promise and polling: siren.pp.ua every 10–12 s with its ETag, never for one region, backing off on
/// errors, never while the Mac sleeps, and only between `.start` and `.stop`.
@MainActor
struct PollingTests {
  @Test
  func noRequestBeforeStartAndNoneAfterStop() async {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Harness.morning))
    let store = harness.makeStore()
    await harness.pass(3600)
    #expect(harness.requests.value.isEmpty)

    await store.send(.start)
    await store.receive(\.primaryAnswered)
    await harness.pass(23)
    // The clock had run an hour before the start.
    #expect(harness.times(Harness.alerts) == [3600, 3611, 3622])

    await store.send(.stop)
    let sent = harness.requests.value.count
    await harness.pass(3600)
    #expect(harness.requests.value.count == sent)
  }

  /// A refusal, as when the feature is removed and the shell takes its hosts back, ends the loop.
  @Test
  func refusalStopsPolling() async {
    let harness = Harness()
    harness.answer(Harness.alerts, .refused(.notAllowed))
    let store = harness.makeStore()
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    await harness.pass(600)
    #expect(harness.times(Harness.alerts) == [0])
    await store.send(.stop)
  }

  @Test
  func sleepStopsPollingAndWakePollsAfter3s() async {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Harness.morning))
    let store = harness.makeStore()
    await store.send(.start)
    await store.receive(\.primaryAnswered)

    harness.power(.willSleep)
    await store.receive(\.power)
    await harness.pass(600)
    #expect(harness.times(Harness.alerts) == [0])

    harness.power(.didWake)
    await store.receive(\.power)
    // The last answer is ten minutes old, the sleep counted: nothing is known until the next one.
    #expect(store.state.reading == .noData)
    await harness.pass(2)
    #expect(harness.times(Harness.alerts) == [0])
    await harness.pass(1)
    #expect(harness.times(Harness.alerts) == [0, 603])
    #expect(store.state.reading == .live)
    await store.send(.stop)
  }

  /// Spec B: after a wake, start in Delayed. A 5 s sleep leaves the last answer 5 s old, yet never Live until the next.
  @Test
  func aShortSleepWakesInDelayed() async {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Harness.morning))
    let store = harness.makeStore()
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    harness.power(.willSleep)
    await store.receive(\.power)
    await harness.pass(5)
    harness.power(.didWake)
    await store.receive(\.power)
    #expect(store.state.reading == .delayed)
    await harness.pass(3)
    #expect(store.state.reading == .live)
    await store.send(.stop)
  }

  @Test
  func pollsEvery10To12sWithIfNoneMatch() async {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Harness.morning, etag: "\"a\""), Harness.notModified())
    let store = harness.makeStore()
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    await harness.pass(34)

    let times = harness.times(Harness.alerts)
    #expect(times == [0, 11, 22, 33])
    #expect(zip(times.dropFirst(), times).allSatisfy { (10...12).contains($0 - $1) })
    let requests = harness.requests(to: Harness.alerts)
    #expect(requests.first?.headers["If-None-Match"] == nil)
    #expect(requests.dropFirst().allSatisfy { $0.headers["If-None-Match"] == "\"a\"" })
    #expect(Polling.primaryEvery == .seconds(10) && Polling.jitterMilliseconds == 0...2000)
    await store.send(.stop)
  }

  /// Every request is for the whole country, alerts or the region list: none would tell the server the hromada.
  @Test
  func neverAsksForOneRegion() async throws {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Harness.morning), Harness.notModified())
    harness.answer(Harness.regions, .answer(InternetResponse(status: 200, body: try Self.bundledRegions())))
    let store = harness.makeStore()
    await store.send(.start)
    await harness.pass(120)
    let asked = Set(harness.requests.value.map { "\($0.request.url.host() ?? "")\($0.request.url.path())" })
    #expect(asked == ["siren.pp.ua/api/v3/alerts", "siren.pp.ua/api/v3/regions"])
    #expect(harness.requests.value.allSatisfy { $0.request.url.query() == nil })
    await store.send(.stop)
  }

  @Test
  func notModifiedKeepsTheSnapshotAndRefreshesItsAge() async {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Harness.morning), Harness.notModified())
    let store = harness.makeStore()
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    let shown = store.state.snapshot
    #expect(shown == Fixture.siren)

    // 34 s after the full answer, three 304s have said it still holds: live.
    await harness.pass(34)
    #expect(store.state.snapshot == shown)
    #expect(store.state.reading == .live)
    #expect(store.state.answeredAt == Harness.start.addingTimeInterval(33))
    await store.send(.stop)
  }

  @Test
  func errorsBackOffTo60sAndA429WaitsForRetryAfter() async {
    let harness = Harness()
    let tooMany = InternetResponse(status: 429, headers: ["Retry-After": "120"])
    harness.answer(Harness.alerts, .failed, .failed, .failed, .failed, .answer(tooMany), Harness.siren(Harness.morning))
    let store = harness.makeStore()
    await store.send(.start)
    await harness.pass(301)
    // 10 doubles to 20, 40, then a minute at most; the 429 asks for two.
    #expect(harness.times(Harness.alerts) == [0, 20, 60, 120, 180, 300])
    await store.send(.stop)
  }

  @Test
  func regionTreeRefreshesWeeklyWithIfNoneMatch() async throws {
    let list = try Self.bundledRegions()

    // Never checked: at the start, without an ETag; the list is saved with its ETag and the time.
    let first = Harness()
    first.answer(Harness.alerts, .refused(.notAllowed))
    first.answer(Harness.regions, .answer(InternetResponse(status: 200, headers: ["ETag": "\"r\""], body: list)))
    let store = first.makeStore { $0.$regionsCheck.withLock { $0 = nil } }
    await store.send(.start)
    await first.pass(1)
    #expect(first.requests(to: Harness.regions).map { $0.headers["If-None-Match"] } == [nil])
    #expect(first.written.value == [AirAlertsFeature.regionsFile])
    #expect(store.state.regionsCheck == RegionsCheck(etag: "\"r\"", checkedAt: Harness.start))
    await store.send(.stop)

    // Checked an hour short of a week ago: asked an hour later, with the ETag, and a 304 keeps the list.
    let later = Harness()
    later.answer(Harness.alerts, .refused(.notAllowed))
    later.answer(Harness.regions, .answer(InternetResponse(status: 304)))
    let week = Harness.start.addingTimeInterval(-7 * 24 * 60 * 60 + 3600)
    let next = later.makeStore { $0.$regionsCheck.withLock { $0 = RegionsCheck(etag: "\"r\"", checkedAt: week) } }
    await next.send(.start)
    await later.pass(3599)
    #expect(later.requests(to: Harness.regions).isEmpty)
    await later.pass(1)
    #expect(later.times(Harness.regions) == [3600])
    #expect(later.requests(to: Harness.regions).first?.headers["If-None-Match"] == "\"r\"")
    #expect(next.state.regionsCheck?.checkedAt == Harness.start.addingTimeInterval(3600))
    #expect(later.written.value.isEmpty)
    await next.send(.stop)
  }

  static func bundledRegions() throws -> Data {
    try Data(contentsOf: #require(Bundle.module.url(forResource: "regions", withExtension: "json")))
  }
}
