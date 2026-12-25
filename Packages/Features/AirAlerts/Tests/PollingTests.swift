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
    await store.receive(\.answered)
    await harness.pass(23)
    // The clock had run an hour before the start.
    #expect(harness.times(Harness.alerts) == [3600, 3611, 3622])

    await store.send(.stop)
    let sent = harness.requests.value.count
    await harness.pass(3600)
    #expect(harness.requests.value.count == sent)
  }

  /// siren.pp.ua is asked only while something shows the alerts: one of the feature's views on screen, the notch or
  /// notifications. When something does again, at once.
  @Test
  func asksOnlyWhileSomethingShowsTheAlerts() async {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Harness.morning), Harness.notModified())
    let store = harness.makeStore { $0.viewsOnScreen = 0 }
    await store.send(.start)
    await harness.pass(60)
    #expect(harness.requests.value.isEmpty)

    // The window opens on the tab: asked at once, then every 11 s.
    await store.send(.viewShown)
    await harness.pass(23)
    #expect(harness.times(Harness.alerts) == [60, 71, 82])

    // It closes: nothing more.
    await store.send(.viewHidden)
    await harness.pass(60)
    #expect(harness.times(Harness.alerts) == [60, 71, 82])

    // The notch switch shows them without a window: asked at once. Notifications too, once the notch is off.
    await store.send(.notchToggled(true))
    await harness.pass(1)
    await store.send(.notificationsToggled(true))
    await store.send(.notchToggled(false))
    await harness.pass(30)
    #expect(harness.times(Harness.alerts) == [60, 71, 82, 143, 154, 165])
    await store.send(.notificationsToggled(false))
    await harness.pass(60)
    #expect(harness.times(Harness.alerts).count == 6)
    await store.send(.stop)
  }

  /// The notch and notifications show the alerts of an area: with both on and none chosen, nothing is asked until one
  /// is, then at once.
  @Test
  func theNotchAndNotificationsAskOnlyWithAnArea() async {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Harness.morning), Harness.notModified())
    let store = harness.makeStore {
      $0.viewsOnScreen = 0
      $0.$settings.withLock {
        $0.area = nil
        $0.showsInNotch = true
        $0.notifies = true
      }
    }
    await store.send(.start)
    await harness.pass(60)
    #expect(harness.requests.value.isEmpty)

    await store.send(.areaChosen("1060"))
    await harness.pass(12)
    #expect(harness.times(Harness.alerts) == [60, 71])
    await store.send(.stop)
  }

  /// Opening the window moves no schedule: the weekly list, overdue and failing, is asked for once an hour at most,
  /// however often the window opens.
  @Test
  func openingTheWindowMovesNoSchedule() async {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Harness.morning), Harness.notModified())
    harness.answer(Harness.regions, .answer(InternetResponse(status: 503)))
    let week = Harness.start.addingTimeInterval(-8 * 24 * 60 * 60)
    let store = harness.makeStore { $0.$regionsCheck.withLock { $0 = RegionsCheck(etag: "\"r\"", checkedAt: week) } }
    await store.send(.start)
    await store.receive(\.answered)
    await harness.pass(1)

    // Both switches off: the window closes and opens again five times in ten minutes.
    for _ in 0..<5 {
      await store.send(.viewHidden)
      await harness.pass(60)
      await store.send(.viewShown)
      await harness.pass(60)
    }
    await harness.pass(300)
    #expect(harness.times(Harness.regions) == [0])
    await store.send(.stop)
  }

  /// A wake moves no schedule either: the weekly list, overdue and failing, waits for its hour, however often the Mac
  /// sleeps and wakes.
  @Test
  func aWakeMovesNoSchedule() async {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Harness.morning), Harness.notModified())
    harness.answer(Harness.regions, .answer(InternetResponse(status: 503)))
    let week = Harness.start.addingTimeInterval(-8 * 24 * 60 * 60)
    let store = harness.makeStore { $0.$regionsCheck.withLock { $0 = RegionsCheck(etag: "\"r\"", checkedAt: week) } }
    await store.send(.start)
    await store.receive(\.answered)

    // The Mac sleeps 5 s, three times in five minutes.
    for _ in 0..<3 {
      await harness.pass(95)
      harness.power(.willSleep)
      await store.receive(\.powerChanged)
      await harness.pass(5)
      harness.power(.didWake)
      await store.receive(\.powerChanged)
    }
    await harness.pass(20 * 60)
    #expect(harness.times(Harness.regions) == [0])
    await store.send(.stop)
  }

  /// A refusal, as when the feature is removed and the shell takes its hosts back, ends the loop.
  @Test
  func refusalStopsPolling() async {
    let harness = Harness()
    harness.answer(Harness.alerts, .refused(.notAllowed))
    let store = harness.makeStore()
    await store.send(.start)
    await store.receive(\.answered)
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
    await store.receive(\.answered)

    harness.power(.willSleep)
    await store.receive(\.powerChanged)
    await harness.pass(600)
    #expect(harness.times(Harness.alerts) == [0])

    harness.power(.didWake)
    await store.receive(\.powerChanged)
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
    await store.receive(\.answered)
    harness.power(.willSleep)
    await store.receive(\.powerChanged)
    await harness.pass(5)
    harness.power(.didWake)
    await store.receive(\.powerChanged)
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
    await store.receive(\.answered)
    await harness.pass(34)

    let times = harness.times(Harness.alerts)
    #expect(times == [0, 11, 22, 33])
    #expect(zip(times.dropFirst(), times).allSatisfy { (10...12).contains($0 - $1) })
    let requests = harness.requests(to: Harness.alerts)
    #expect(requests.first?.headers["If-None-Match"] == nil)
    #expect(requests.dropFirst().allSatisfy { $0.headers["If-None-Match"] == "\"a\"" })
    #expect(Polling.every == .seconds(10) && Polling.jitterMilliseconds == 0...2000)
    await store.send(.stop)
  }

  /// Every request is for the whole country, alerts or the region list: none would tell the server the area.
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
    await store.receive(\.answered)
    let shown = store.state.snapshot
    #expect(shown == Fixture.siren)

    // 34 s after the full answer, three 304s have said it still holds: live, updated as of the last one less its 1 s.
    await harness.pass(34)
    #expect(store.state.snapshot == shown)
    #expect(store.state.reading == .live)
    #expect(store.state.updatedAt == Harness.start.addingTimeInterval(32))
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

  /// A 429 that asks for a second never cuts the back-off short: the waits still double from 20 s.
  @Test
  func a429NeverWaitsLessThanTheBackOff() async {
    let harness = Harness()
    harness.answer(Harness.alerts, .answer(InternetResponse(status: 429, headers: ["Retry-After": "1"])))
    let store = harness.makeStore()
    await store.send(.start)
    await harness.pass(60)
    #expect(harness.times(Harness.alerts) == [0, 20, 60])
    await store.send(.stop)
  }

  /// The weekly list is read off the main thread, after its answer: the answer itself changes nothing.
  @Test
  func aRegionListIsReadAfterItsAnswer() async {
    let harness = Harness()
    let store = harness.makeStore { $0.isEnabled = true }
    let list = Data(#"{"states": [{"regionId": "19", "regionName": "Полтавська область", "regionType": "State"}]}"#.utf8)
    await store.send(.regionsAnswered(.answer(InternetResponse(status: 200, body: list))))
    #expect(store.state.regions == Fixture.regions)
    await store.receive(\.regionsRead, timeout: .seconds(30))
    #expect(store.state.regions?.regions.keys.sorted() == ["19"])
    #expect(harness.written.value == [AirAlertsFeature.regionsFile])
    await store.send(.stop)
  }

  /// A weekly list that doesn't hold together, an id listed twice, is turned down: the tree in use stays, nothing is
  /// saved, and the list is asked for again an hour later.
  @Test
  func aRegionListThatDoesntHoldTogetherIsTurnedDown() async {
    let harness = Harness()
    let twice = Data(#"{"states": [{"regionId": "1", "regionName": "А", "regionType": "State", "regionChildIds": [{"regionId": "2", "regionName": "Б", "regionType": "District", "regionChildIds": [{"regionId": "1", "regionName": "В", "regionType": "Community"}]}]}]}"#.utf8)
    harness.answer(Harness.alerts, .refused(.notAllowed))
    harness.answer(Harness.regions, .answer(InternetResponse(status: 200, headers: ["ETag": "\"r\""], body: twice)))
    let store = harness.makeStore { $0.$regionsCheck.withLock { $0 = nil } }
    await store.send(.start)
    await harness.clock.advance()
    await store.receive(\.regionsRead, timeout: .seconds(30))
    #expect(store.state.regions == Fixture.regions)
    #expect(harness.written.value.isEmpty)
    await harness.pass(3600)
    #expect(harness.times(Harness.regions) == [0, 3600])
    await store.send(.stop)
  }

  /// A start reads the saved or bundled tree off the main thread, here for 2 s; a weekly list that comes in first is
  /// newer, and the read never replaces it.
  @Test
  func aTreeReadAtTheStartNeverReplacesANewerList() async {
    let harness = Harness()
    harness.readTakes = .seconds(2)
    let list = Data(#"{"states": [{"regionId": "19", "regionName": "Полтавська область", "regionType": "State"}]}"#.utf8)
    harness.answer(Harness.alerts, .refused(.notAllowed))
    harness.answer(Harness.regions, .answer(InternetResponse(status: 200, headers: ["ETag": "\"r\""], body: list)))
    let store = harness.makeStore {
      $0.regions = nil
      $0.map = nil
      $0.$regionsCheck.withLock { $0 = nil }
    }
    await store.send(.start)
    await harness.clock.advance()
    await store.receive(\.regionsRead, timeout: .seconds(30))
    #expect(store.state.regions?.regions.keys.sorted() == ["19"])
    await harness.pass(2)
    #expect(store.state.map != nil)
    #expect(store.state.regions?.regions.keys.sorted() == ["19"])
    await store.send(.stop)
  }

  /// siren.pp.ua names a region the tree doesn't know, as after a renumbering: the list is asked for at once, and again at
  /// most once an hour.
  @Test
  func anUnknownRegionAsksForTheListAtOnceAndAtMostHourly() async {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Fixture.siren([("9109", "AIR", ["Red"], "2026-12-02T10:15:00Z")])))
    harness.answer(Harness.regions, .answer(InternetResponse(status: 304)))
    let store = harness.makeStore { $0.$regionsCheck.withLock { $0 = RegionsCheck(etag: "\"r\"", checkedAt: Harness.start) } }
    await store.send(.start)
    await store.receive(\.answered)
    await harness.pass(3599)
    #expect(harness.times(Harness.regions) == [0])
    // siren.pp.ua is asked every 11 s: the first answer past the hour asks for the list again. That is at 3608 s, or a little
    // later where the machine is slow and one of the three hundred rounds before came a second late.
    await harness.pass(20)
    let asked = harness.times(Harness.regions)
    #expect(asked.count == 2 && asked[1] >= 3600)
    await store.send(.stop)
  }

  /// The check speaks for the list on disk. A new list that can't be written, as on a full disk, keeps neither its ETag nor
  /// its time: the next start reads the old one again, and a 304 to the new one's ETag would keep that for good.
  @Test
  func aListThatCouldntBeWrittenIsAskedForAgain() async {
    let harness = Harness()
    let list = Data(#"{"states": [{"regionId": "19", "regionName": "Полтавська область", "regionType": "State"}]}"#.utf8)
    harness.answer(Harness.alerts, .refused(.notAllowed))
    harness.answer(Harness.regions, .answer(InternetResponse(status: 200, headers: ["ETag": "\"new\""], body: list)))
    let old = RegionsCheck(etag: "\"old\"", checkedAt: Harness.start.addingTimeInterval(-8 * 24 * 60 * 60))
    let store = harness.makeStore { $0.$regionsCheck.withLock { $0 = old } }
    store.dependencies.fileClient.write = { _, _ in throw CocoaError(.fileWriteOutOfSpace) }
    for _ in 0..<2 {
      await store.send(.start)
      await harness.clock.advance()
      await store.receive(\.regionsRead, timeout: .seconds(60))
      #expect(store.state.regions?.regions.keys.sorted() == ["19"])
      await store.send(.stop)
      // The write has ended too.
      await store.finish(timeout: .seconds(60))
      #expect(store.state.regionsCheck == old)
    }
    #expect(harness.requests(to: Harness.regions).map { $0.headers["If-None-Match"] } == ["\"old\"", "\"old\""])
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
    await first.clock.advance()
    await store.receive(\.regionsRead, timeout: .seconds(30))
    await store.send(.stop)
    await store.finish(timeout: .seconds(60))
    #expect(first.requests(to: Harness.regions).map { $0.headers["If-None-Match"] } == [nil])
    #expect(first.written.value == [AirAlertsFeature.regionsFile])
    #expect(store.state.regionsCheck == RegionsCheck(etag: "\"r\"", checkedAt: Harness.start))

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

  /// A request that brings no answer keeps why: no connection is the Mac's, never a source's; anything else, as a
  /// timeout, the source's.
  @Test
  func aFailureKeepsItsKind() {
    #expect(Outcome(URLError(.notConnectedToInternet)) == .offline)
    #expect(Outcome(URLError(.networkConnectionLost)) == .offline)
    #expect(Outcome(URLError(.timedOut)) == .failed)
    #expect(Outcome(URLError(.cannotFindHost)) == .failed)
    #expect(Outcome(InternetRefusal.notAllowed) == .refused(.notAllowed))
  }

  nonisolated static func bundledRegions() throws -> Data {
    try Data(contentsOf: #require(Bundle.module.url(forResource: "regions", withExtension: "json")))
  }
}
