import ComposableArchitecture
import Foundation
import Testing
import VortexCore
import VortexPlatform

@testable import FeatureOutages

/// Rounds over the region's sources: when they run, what they ask, which answer is shown, and what failing shows.
@MainActor
struct OutagesRoundTests {
  @Test
  func noRequestBeforeStartAndNoneAfterStop() async throws {
    let harness = Harness()
    try harness.answerPOE()
    await harness.pass(minutes: 60)
    #expect(harness.requests.value.isEmpty)

    await harness.start()
    // Only the chosen region's source, POE's two pages: its answer gives the schedule.
    #expect(harness.requests.value.map(\.url.host) == ["www.poe.pl.ua", "www.poe.pl.ua"])
    #expect(harness.store.state.schedule?.source == .poe)

    await harness.store.send(.stop)
    let count = harness.requests.value.count
    await harness.pass(minutes: 3 * 60)
    #expect(harness.requests.value.count == count)
  }

  @Test
  func pollsEvery15MinutesWithJitterAndAfterWake() async throws {
    let harness = Harness()
    try harness.answerPOE()
    await harness.start()
    #expect(harness.requests(to: poe + "dynamicgpv").count == 1)
    await harness.pass(minutes: 14)
    #expect(harness.requests(to: poe + "dynamicgpv").count == 1)
    // 15 minutes and the generator's random minute either way, here none.
    await harness.pass(minutes: 1)
    await harness.store.receive(\.roundEnded)
    #expect(harness.requests(to: poe + "dynamicgpv").count == 2)

    // Asleep, nothing is asked; a wake asks at once.
    harness.power.continuation.yield(.willSleep)
    await harness.store.receive(\.powerChanged)
    await harness.pass(minutes: 40)
    #expect(harness.requests(to: poe + "dynamicgpv").count == 2)
    harness.power.continuation.yield(.didWake)
    await harness.store.receive(\.roundEnded)
    #expect(harness.requests(to: poe + "dynamicgpv").count == 3)
    await harness.store.send(.stop)
  }

  /// The tab asks again when it shows a schedule over 15 minutes old, not before.
  @Test
  func theTabAsksAgainOnlyForAScheduleOver15MinutesOld() async throws {
    let harness = Harness()
    try harness.answerPOE()
    await harness.start()
    await harness.pass(minutes: 10)
    await harness.store.send(.tabShown)
    await harness.store.send(.tabHidden)
    #expect(harness.requests(to: poe + "dynamicgpv").count == 1)
    // A failed round keeps the old schedule; the tab's showing asks again.
    harness.stopAnswering()
    await harness.pass(minutes: 5)
    await harness.store.receive(\.roundEnded)
    try harness.answerPOE()
    await harness.pass(minutes: 2)
    await harness.store.send(.tabShown)
    await harness.store.receive(\.roundEnded)
    #expect(harness.requests(to: poe + "dynamicgpv").count == 3)
    await harness.store.send(.stop)
  }

  @Test
  func errorsDoubleTheWaitTo2HoursAndA429WaitsForRetryAfter() async throws {
    let harness = Harness()
    harness.answer(poe, 503)
    harness.answer(svitlobot, 503)
    await harness.start()
    #expect(harness.store.state.failures == 1)
    // Each failure doubles the wait: 30 minutes, then 60.
    await harness.pass(minutes: 29)
    #expect(harness.requests(to: poe + "dynamicgpv").count == 1)
    await harness.pass(minutes: 1)
    await harness.store.receive(\.roundEnded)
    #expect(harness.requests(to: poe + "dynamicgpv").count == 2)
    await harness.pass(minutes: 59)
    #expect(harness.requests(to: poe + "dynamicgpv").count == 2)
    await harness.pass(minutes: 1)
    await harness.store.receive(\.roundEnded)
    #expect(harness.store.state.failures == 3)
    // 120 minutes then, and never more.
    await harness.pass(minutes: 120)
    await harness.store.receive(\.roundEnded)
    await harness.pass(minutes: 120)
    await harness.store.receive(\.roundEnded)
    #expect(harness.requests(to: poe + "dynamicgpv").count == 5)

    // A 429 waits as long as it asks, past the doubling.
    harness.answer(poe + "dynamicgpv-info.php", 429, headers: ["Retry-After": "10800"])
    await harness.pass(minutes: 120)
    await harness.store.receive(\.roundEnded)
    await harness.pass(minutes: 179)
    #expect(harness.requests(to: poe + "dynamicgpv").count == 6)
    await harness.pass(minutes: 1)
    await harness.store.receive(\.roundEnded)
    #expect(harness.requests(to: poe + "dynamicgpv").count == 7)
    await harness.store.send(.stop)
  }

  @Test
  func invalidFirstSourceFallsThroughToTheNext() async throws {
    let harness = Harness()
    // POE answers a page that isn't its schedule: Svitlobot's week is shown.
    harness.answer(poe, body: Data("<html>Технічні роботи</html>".utf8))
    try harness.answer(svitlobot + "poltava/5.1.json", fixture: "svitlobot-poltava-1.1.json")
    await harness.start()
    // The fixture is 1.1's week: no such queue as 5.1 in it.
    #expect(harness.store.state.schedule == nil)
    #expect(harness.store.state.updateFailed)

    harness.answer(svitlobot + "poltava/5.1.json", body: try fixture("svitlobot-poltava-1.1.json").replacingGroup())
    await harness.store.send(.refresh)
    await harness.store.receive(\.roundEnded)
    #expect(harness.store.state.schedule?.source == .svitlobot(region: "poltava"))
    #expect(!harness.store.state.updateFailed)
    await harness.store.send(.stop)
  }

  /// With every source failing the day is never green: an hour on, the last good schedule shows only its off and maybe,
  /// with its age, and the tab says it couldn't update. With none ever, it's grey at once.
  @Test
  func allSourcesFailingIsGreyWithTheLastGoodAge() async throws {
    let harness = Harness()
    try harness.answerPOE()
    await harness.start()
    let fetched = try #require(harness.store.state.schedule?.fetched)
    harness.stopAnswering()

    // Rounds fail at 12:35 and, 30 minutes on, at 13:05.
    await harness.pass(minutes: 15)
    await harness.store.receive(\.roundEnded)
    await harness.pass(minutes: 30)
    await harness.store.receive(\.roundEnded)
    // At 13:19 the feature's clock last ticked at 13:10: 50 minutes after the last good round, still fresh.
    await harness.pass(minutes: 14)
    await harness.settle()
    #expect(harness.store.state.updateFailed)
    #expect(!harness.store.state.couldNotUpdate)
    #expect(harness.store.state.shownSchedule?.day(KyivDay(recorded))?.slots.contains(.on) == true)

    // The 13:30 tick: 70 minutes.
    await harness.pass(minutes: 11)
    await harness.settle()
    #expect(harness.store.state.isStale)
    #expect(harness.store.state.couldNotUpdate)
    #expect(harness.store.state.schedule?.fetched == fetched)
    let shown = try #require(harness.store.state.shownSchedule?.day(KyivDay(recorded)))
    #expect(!shown.slots.contains(.on))
    #expect(shown.slots.contains(.off) && shown.slots.contains(.maybe))
    await harness.store.send(.stop)

    let fresh = Harness()
    await fresh.start()
    #expect(fresh.store.state.schedule == nil)
    #expect(fresh.store.state.couldNotUpdate)
    #expect(fresh.store.state.shownSchedule?.state(at: recorded) ?? .unknown == .unknown)
    await fresh.store.send(.stop)
  }

  /// A queue is gone only when every source that answered lacks it; one that failed makes it «Не вдалося оновити».
  @Test
  func deadQueueAsksToChooseAnother() async throws {
    let yasno = "https://app.yasno.ua/api/blackout-service/public/shutdowns/regions/3/dsos/301/planned-outages"
    let mirror = "https://raw.githubusercontent.com/uapowerguardkit/outage-data-ua/main/data/dnipro.json"
    // DTEK Dnipro renumbers: neither source has 5.1 any more.
    var queues = try #require(try JSONSerialization.jsonObject(with: fixture("yasno-dnipro-301.json")) as? [String: Any])
    queues["5.1"] = nil
    let midnight = Int(KyivDay(recorded).start.timeIntervalSince1970)
    let hours = (1...24).map { #""\#($0)": "yes""# }.joined(separator: ", ")
    let dnipro = #"{"fact": {"data": {"\#(midnight)": {"GPV1.1": {\#(hours)}}}}}"#

    let harness = Harness(region: "dnipropetrovsk", queue: "5.1")
    harness.answer(yasno, body: try JSONSerialization.data(withJSONObject: queues))
    harness.answer(mirror, 503)
    await harness.start()
    #expect(harness.store.state.goneQueue == nil)
    #expect(harness.store.state.couldNotUpdate)

    harness.answer(mirror, body: Data(dnipro.utf8))
    await harness.store.send(.refresh)
    await harness.store.receive(\.roundEnded)
    #expect(harness.store.state.goneQueue == "5.1")
    #expect(!harness.store.state.couldNotUpdate)
    #expect(harness.store.state.schedule == nil)
    // Rounds go on: should the queue come back, it shows again.
    #expect(harness.store.state.queue == "5.1")
    await harness.store.send(.stop)
  }

  /// A source's answer is saved; the next request asks whether it changed, and a 304 keeps it.
  @Test
  func notModifiedKeepsTheSavedAnswer() async throws {
    let harness = Harness(region: "kyiv-oblast", queue: "1.1")
    let mirror = "https://raw.githubusercontent.com/uapowerguardkit/outage-data-ua/main/data/kyiv-region.json"
    try harness.answer(mirror, fixture: "outage-data-ua-kyiv-region.json", headers: ["ETag": #"W/"one""#])
    await harness.start()
    let first = try #require(harness.store.state.schedule)
    #expect(harness.requests(to: mirror).last?.headers["If-None-Match"] == nil)

    harness.answer(mirror, 304)
    await harness.pass(minutes: 15)
    await harness.store.receive(\.roundEnded)
    #expect(harness.requests(to: mirror).last?.headers["If-None-Match"] == #"W/"one""#)
    #expect(harness.store.state.schedule?.days == first.days)
    #expect(harness.store.state.schedule?.fetched == recorded + 15 * 60)
    await harness.store.send(.stop)
  }

  /// outage-data-ua's ETag changes with every run of its job: an answer whose content hashes are the ones saved isn't
  /// read again, whatever else it holds.
  @Test
  func contentHashSkipsReparsing() async throws {
    let harness = Harness(region: "kyiv-oblast", queue: "1.1")
    let mirror = "https://raw.githubusercontent.com/uapowerguardkit/outage-data-ua/main/data/kyiv-region.json"
    harness.answer(mirror, body: try fixture("outage-data-ua-kyiv-region.json"))
    await harness.start()
    let first = try #require(harness.store.state.schedule)

    // The same hashes over a day off from start to end: never read.
    harness.answer(mirror, body: try kyivRegion(allOff: true, contentHash: nil))
    await harness.pass(minutes: 15)
    await harness.store.receive(\.roundEnded)
    #expect(harness.store.state.schedule?.days == first.days)

    // New hashes: read.
    harness.answer(mirror, body: try kyivRegion(allOff: true, contentHash: "new"))
    await harness.pass(minutes: 15)
    await harness.store.receive(\.roundEnded)
    #expect(harness.store.state.schedule?.days.first?.slots == Array(repeating: .off, count: 48))
    await harness.store.send(.stop)
  }

  /// The recorded kyiv-region.json, 1.1 off all day if asked, and another content hash if given.
  private func kyivRegion(allOff: Bool, contentHash: String?) throws -> Data {
    var file = try #require(try JSONSerialization.jsonObject(with: fixture("outage-data-ua-kyiv-region.json")) as? [String: Any])
    var fact = try #require(file["fact"] as? [String: Any])
    var days = try #require(fact["data"] as? [String: [String: [String: String]]])
    if allOff {
      for day in days.keys { days[day]?["GPV1.1"] = Dictionary(uniqueKeysWithValues: (1...24).map { ("\($0)", "no") }) }
    }
    fact["data"] = days
    file["fact"] = fact
    if let contentHash, var meta = file["meta"] as? [String: Any] {
      meta["contentHash"] = contentHash
      file["meta"] = meta
    }
    return try JSONSerialization.data(withJSONObject: file)
  }

  /// After a relaunch the last good schedule shows with its age, never as new: a round failing over an hour after it
  /// came says so.
  @Test
  func lastGoodScheduleShowsAfterARelaunchWithItsAge() async throws {
    let earlier = Harness()
    try earlier.answerPOE()
    await earlier.start()
    await earlier.store.send(.stop)

    let harness = Harness()
    harness.files.setValue(earlier.files.value)
    harness.now.setValue(recorded + 2 * 3600)
    await harness.start()
    #expect(harness.store.state.schedule?.fetched == recorded)
    #expect(harness.store.state.isStale)
    #expect(harness.store.state.couldNotUpdate)
    await harness.store.send(.stop)
  }
}

extension Data {
  /// A Svitlobot week of 1.1 as 5.1's.
  fileprivate func replacingGroup() -> Data {
    Data(String(decoding: self, as: UTF8.self).replacingOccurrences(of: #""group": "1.1""#, with: #""group": "5.1""#).utf8)
  }
}
