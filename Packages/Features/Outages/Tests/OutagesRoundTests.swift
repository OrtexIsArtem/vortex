import ComposableArchitecture
import Foundation
import Testing
import VortexCore
import VortexPlatform

@testable import FeatureOutages

/// Rounds over the region's sources: when they run, what they ask, which answer is shown, and what failing shows.
@MainActor
struct OutagesRoundTests {
  /// Nothing is asked before start or after stop, whatever asks for a round; in between, only the chosen region's
  /// source.
  @Test
  func noRequestBeforeStartAndNoneAfterStop() async throws {
    let harness = Harness()
    try harness.answerPOE()
    await askForRounds(harness, queue: "5.2")
    await harness.pass(minutes: 60)
    #expect(harness.requests.value.isEmpty)

    await harness.start()
    // POE's two pages: its answer gives the schedule.
    #expect(harness.requests.value.map(\.url.host) == ["www.poe.pl.ua", "www.poe.pl.ua"])
    #expect(harness.store.state.schedule?.source == .poe)

    await harness.store.send(.stop)
    let count = harness.requests.value.count
    await askForRounds(harness, queue: "5.1")
    await harness.pass(minutes: 3 * 60)
    #expect(harness.requests.value.count == count)
  }

  /// Everything that asks for a round: the tab showing, a refresh, a new queue and a wake.
  private func askForRounds(_ harness: Harness, queue: String) async {
    await harness.store.send(.tabShown)
    await harness.store.send(.refresh)
    await harness.store.send(.queueChosen(queue))
    await harness.store.send(.powerChanged(.didWake))
  }

  /// A round every 15 minutes, a minute either way at random: 14 minutes on with the generator's least number (1: 0
  /// makes the standard library ask again for ever), 16 with its greatest. Asleep, nothing is asked; a wake asks once
  /// the network is back, 3 s later.
  @Test(arguments: [(UInt64(1), 14), (UInt64.max, 16)])
  func pollsEvery15MinutesWithJitterAndAfterWake(random: UInt64, minutes: Int) async throws {
    let harness = Harness(random: random)
    try harness.answerPOE()
    await harness.start()
    await harness.pass(minutes: minutes - 1)
    #expect(harness.requests(to: poe + "dynamicgpv").count == 1)
    await harness.pass(minutes: 1)
    await harness.store.receive(\.roundEnded)
    #expect(harness.requests(to: poe + "dynamicgpv").count == 2)

    harness.power.continuation.yield(.willSleep)
    await harness.store.receive(\.powerChanged)
    await harness.pass(minutes: 40)
    #expect(harness.requests(to: poe + "dynamicgpv").count == 2)
    harness.power.continuation.yield(.didWake)
    await harness.store.receive(\.powerChanged)
    await harness.pass(seconds: 2)
    #expect(harness.requests(to: poe + "dynamicgpv").count == 2)
    await harness.pass(seconds: 1)
    await harness.store.receive(\.roundEnded)
    #expect(harness.requests(to: poe + "dynamicgpv").count == 3)
    await harness.store.send(.stop)
  }

  /// A wake's round may still beat the network: when it fails, one more round comes a minute later, and neither failure
  /// adds to the back-off. Here that one fails too, and the next round comes 15 minutes on, not the back-off's 30.
  @Test
  func aFailedRoundAfterAWakeIsTriedOnceMoreAMinuteLater() async throws {
    let harness = Harness()
    try harness.answerPOE()
    await harness.start()
    harness.power.continuation.yield(.willSleep)
    await harness.store.receive(\.powerChanged)
    await harness.pass(minutes: 3 * 60)
    harness.stopAnswering()
    harness.power.continuation.yield(.didWake)
    await harness.store.receive(\.powerChanged)
    await harness.pass(seconds: 3)
    await harness.store.receive(\.roundEnded)
    #expect(harness.requests(to: poe + "dynamicgpv").count == 2)
    #expect(harness.store.state.failures == 0)

    await harness.pass(seconds: 59)
    #expect(harness.requests(to: poe + "dynamicgpv").count == 2)
    await harness.pass(seconds: 1)
    await harness.store.receive(\.roundEnded)
    #expect(harness.requests(to: poe + "dynamicgpv").count == 3)
    #expect(harness.store.state.failures == 0)

    try harness.answerPOE()
    await harness.pass(minutes: 14)
    #expect(harness.requests(to: poe + "dynamicgpv").count == 3)
    await harness.pass(minutes: 1)
    await harness.store.receive(\.roundEnded)
    #expect(harness.requests(to: poe + "dynamicgpv").count == 4)
    #expect(harness.store.state.schedule?.fetched == harness.now.value)
    await harness.store.send(.stop)
  }

  /// The tab asks again only for a schedule over 15 minutes old, and only once no wait is under way: a failed round's
  /// back-off holds it back as it holds the polls.
  @Test
  func theTabAsksOnlyForAnOldScheduleWithNoWaitUnderWay() async throws {
    let harness = Harness()
    try harness.answerPOE()
    await harness.start()
    await harness.pass(minutes: 10)
    await harness.store.send(.tabShown)
    #expect(harness.requests(to: poe + "dynamicgpv").count == 1)

    // The 12:35 round fails, and the next waits 30 minutes: the tab showing at 12:37 and at 12:50 asks nothing.
    harness.stopAnswering()
    await harness.pass(minutes: 5)
    await harness.store.receive(\.roundEnded)
    try harness.answerPOE()
    for minutes in [2, 13] {
      await harness.pass(minutes: minutes)
      await harness.store.send(.tabShown)
    }
    #expect(harness.requests(to: poe + "dynamicgpv").count == 2)

    // Asleep past the 13:05 round with no wake heard: the tab asks as it shows.
    harness.power.continuation.yield(.willSleep)
    await harness.store.receive(\.powerChanged)
    await harness.pass(minutes: 20)
    await harness.store.send(.tabShown)
    await harness.store.receive(\.roundEnded)
    #expect(harness.requests(to: poe + "dynamicgpv").count == 3)
    await harness.store.send(.stop)
  }

  /// The tab asks for no round while one is under way: here a wake's, which the network is slow to answer, in its 3 s
  /// wait and then as POE's request waits. That round ends as a wake's, and its failure doesn't add to the back-off.
  @Test
  func theTabAsksForNoRoundWhileOneIsUnderWay() async throws {
    let harness = Harness()
    try harness.answerPOE()
    await harness.start()
    harness.power.continuation.yield(.willSleep)
    await harness.store.receive(\.powerChanged)
    await harness.pass(minutes: 3 * 60)
    // Every request times out 5 s on.
    harness.store.dependencies.internetClient.get = { [clock = harness.clock, requests = harness.requests] _, request in
      requests.withValue { $0.append(request) }
      try await clock.sleep(for: .seconds(5))
      throw URLError(.timedOut)
    }
    harness.power.continuation.yield(.didWake)
    await harness.store.receive(\.powerChanged)
    for seconds in [1, 3] {
      await harness.pass(seconds: seconds)
      await harness.store.send(.tabShown)
    }
    // POE's request, then Svitlobot's, time out.
    for _ in 0..<20 { await harness.pass(seconds: 1) }
    await harness.store.receive(\.roundEnded)
    #expect(harness.requests(to: poe + "dynamicgpv").count == 2)
    #expect(harness.store.state.lastRound == .failed)
    #expect(harness.store.state.failures == 0)
    await harness.store.send(.stop)
  }

  @Test
  func errorsDoubleTheWaitTo2Hours() async throws {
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
    await harness.store.send(.stop)
  }

  /// A source that answers with a Retry-After isn't asked till then, while the next source answers: POE's 429 asks for
  /// two hours, and rounds every 15 minutes go to Svitlobot only until 14:20.
  @Test
  func aSourceWaitsOutItsRetryAfterWhileTheNextAnswers() async throws {
    let harness = Harness()
    harness.answer(poe, 429, headers: ["Retry-After": "7200"])
    harness.answer(svitlobot + "poltava/5.1.json", body: try fixture("svitlobot-poltava-1.1.json").replacingGroup())
    await harness.start()
    #expect(harness.store.state.schedule?.source == .svitlobot(region: "poltava"))
    for _ in 1...7 {
      await harness.pass(minutes: 15)
      await harness.store.receive(\.roundEnded)
    }
    #expect(harness.requests(to: poe).count == 1)
    #expect(harness.requests(to: svitlobot).count == 8)
    await harness.pass(minutes: 15)
    await harness.store.receive(\.roundEnded)
    #expect(harness.requests(to: poe).count == 2)
    await harness.store.send(.stop)
  }

  /// A Retry-After outlives a region that doesn't ask its source: the source's answers go, but its time stays till it
  /// passes, so that Poltava, chosen again within POE's two hours, doesn't ask POE before then. Once the time has
  /// passed, the next such change removes the file whole.
  @Test
  func aRetryAfterOutlivesARegionThatDoesNotAskTheSource() async throws {
    let harness = Harness()
    harness.answer(poe, 429, headers: ["Retry-After": "7200"])
    harness.answer(svitlobot + "poltava/5.1.json", body: try fixture("svitlobot-poltava-1.1.json").replacingGroup())
    await harness.start()
    #expect(harness.requests(to: poe).count == 1)

    await harness.store.send(.regionChosen("kyiv")).finish()
    let kept = try JSONDecoder().decode(SavedAnswers.self, from: try #require(harness.files.value[Source.poe.savedFile]))
    #expect(kept.answers.isEmpty && kept.notBefore == recorded + 7200)
    await harness.store.send(.regionChosen("poltava")).finish()
    await harness.store.send(.queueChosen("5.1"))
    await harness.store.receive(\.lastGoodLoaded)
    await harness.store.receive(\.roundEnded)
    #expect(harness.requests(to: poe).count == 1)
    #expect(harness.store.state.schedule?.source == .svitlobot(region: "poltava"))

    harness.now.setValue(recorded + 7200)
    await harness.store.send(.regionChosen("kyiv")).finish()
    #expect(harness.files.value[Source.poe.savedFile] == nil)
    await harness.store.send(.stop)
  }

  /// A Retry-After's saved time reads back as a day from now at most, as no Retry-After asks for more: one saved while
  /// the Mac's clock ran ahead, here 400 days ahead of it, holds POE back a day, not 400, round after round, and a
  /// region that doesn't ask POE keeps that day alone.
  @Test
  func aSavedRetryAfterHoldsItsSourceBackADayAtMost() async throws {
    let day: TimeInterval = 24 * 3600
    let saved = SavedAnswers(fetched: .distantPast, answers: [], notBefore: recorded + 400 * day)
    let ahead = try JSONEncoder().encode(saved)
    let harness = Harness()
    try harness.answerPOE()
    harness.answer(svitlobot + "poltava/5.1.json", body: try fixture("svitlobot-poltava-1.1.json").replacingGroup())
    harness.files.setValue([Source.poe.savedFile: ahead])
    await harness.start()
    #expect(harness.requests(to: poe).isEmpty)
    #expect(harness.store.state.schedule?.source == .svitlobot(region: "poltava"))
    harness.now.setValue(recorded + day - 60)
    await harness.store.send(.refresh)
    await harness.store.receive(\.roundEnded)
    #expect(harness.requests(to: poe).isEmpty)
    harness.now.setValue(recorded + day)
    await harness.store.send(.refresh)
    await harness.store.receive(\.roundEnded)
    #expect(harness.requests(to: poe + "dynamicgpv").count == 1)

    harness.files.withValue { $0[Source.poe.savedFile] = ahead }
    await harness.store.send(.regionChosen("kyiv")).finish()
    let kept = try JSONDecoder().decode(SavedAnswers.self, from: try #require(harness.files.value[Source.poe.savedFile]))
    #expect(kept.notBefore == recorded + 2 * day)
    await harness.store.send(.stop)
  }

  /// A Retry-After on a page the source can do without holds nothing back: POE's regimes ask for two hours, and the
  /// next round still shows POE's own table, its switching half-hours maybe, not Svitlobot's whole hours.
  @Test
  func aRetryAfterOnAPageTheSourceCanDoWithoutHoldsNothingBack() async throws {
    let harness = Harness()
    try harness.answer(poe + "dynamicgpv-info.php", fixture: "poe-dynamicgpv-info.html")
    harness.answer(poe + "dynamic-unloading-info.php", 429, headers: ["Retry-After": "7200"])
    harness.answer(svitlobot + "poltava/5.1.json", body: try fixture("svitlobot-poltava-1.1.json").replacingGroup())
    await harness.start()
    #expect(harness.store.state.schedule?.source == .poe)
    await harness.pass(minutes: 15)
    await harness.store.receive(\.roundEnded)
    #expect(harness.store.state.schedule?.source == .poe)
    #expect(harness.requests(to: poe + "dynamicgpv").count == 2)
    #expect(harness.requests(to: svitlobot).isEmpty)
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
    #expect(harness.store.state.lastRound == .failed)

    harness.answer(svitlobot + "poltava/5.1.json", body: try fixture("svitlobot-poltava-1.1.json").replacingGroup())
    await harness.store.send(.refresh)
    await harness.store.receive(\.roundEnded)
    #expect(harness.store.state.schedule?.source == .svitlobot(region: "poltava"))
    #expect(harness.store.state.lastRound == .updated)
    await harness.store.send(.stop)
  }

  /// POE's regimes give only the notice: when their request fails, POE's own table shows without one, not Svitlobot's
  /// whole hours.
  @Test
  func aFailedRegimesRequestKeepsPOEsTable() async throws {
    let harness = Harness()
    try harness.answer(poe + "dynamicgpv-info.php", fixture: "poe-dynamicgpv-info.html")
    harness.answer(poe + "dynamic-unloading-info.php", 500)
    harness.answer(svitlobot + "poltava/5.1.json", body: try fixture("svitlobot-poltava-1.1.json").replacingGroup())
    await harness.start()
    #expect(harness.store.state.schedule?.source == .poe)
    #expect(harness.store.state.schedule?.notice == nil)
    #expect(harness.requests(to: svitlobot).isEmpty)
    await harness.store.send(.stop)
  }

  /// With every source failing, the last good schedule stays as it was, with its age, and once it's over an hour old
  /// the tab says it couldn't update. A day the schedule doesn't have is unknown, never on: here tomorrow. With no
  /// schedule ever fetched, the tab says it couldn't update too.
  @Test
  func allSourcesFailingKeepsTheLastScheduleWithItsAge() async throws {
    let harness = Harness()
    try harness.answerPOE()
    await harness.start()
    let schedule = try #require(harness.store.state.schedule)
    harness.stopAnswering()

    // Rounds fail at 12:35 and, 30 minutes on, at 13:05.
    await harness.pass(minutes: 15)
    await harness.store.receive(\.roundEnded)
    await harness.pass(minutes: 30)
    await harness.store.receive(\.roundEnded)
    // 13:19, 59 minutes after the last good round.
    await harness.pass(minutes: 14)
    await harness.settle()
    #expect(harness.store.state.lastRound == .failed)
    #expect(!harness.store.state.keepsStaleSchedule)

    // 13:30, 70 minutes: the tab and the widget keep the schedule, its periods, and say so by it.
    await harness.pass(minutes: 11)
    await harness.settle()
    #expect(harness.store.state.keepsStaleSchedule)
    #expect(harness.store.state.headline(KyivDay(recorded)) == .schedule)
    #expect(harness.store.state.schedule == schedule)
    #expect(schedule.day(KyivDay(recorded).next) == nil)
    // At 16:00 the last good schedule says the power is on, and so does the tab; at 16:00 tomorrow, a day it doesn't
    // have, it says nothing: unknown, never on.
    await harness.pass(minutes: 150)
    await harness.settle()
    #expect(harness.store.state.keepsStaleSchedule)
    #expect(harness.store.state.schedule?.state(at: harness.store.state.now) == .on)
    #expect(harness.store.state.schedule?.state(at: harness.store.state.now + 24 * 3600) == .unknown)
    await harness.store.send(.stop)

    // With none ever, the widget's body says it instead (`headline`), not its name's line.
    let fresh = Harness()
    await fresh.start()
    #expect(fresh.store.state.schedule == nil)
    #expect(fresh.store.state.headline(KyivDay(recorded)) == .couldNotUpdate)
    #expect(!fresh.store.state.keepsStaleSchedule)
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
    #expect(harness.store.state.lastRound == .failed)

    harness.answer(mirror, body: Data(dnipro.utf8))
    await harness.store.send(.refresh)
    await harness.store.receive(\.roundEnded)
    #expect(harness.store.state.goneQueue == "5.1")
    #expect(harness.store.state.lastRound == .queueGone)
    #expect(harness.store.state.schedule == nil)
    // Rounds go on: should the queue come back, it shows again.
    #expect(harness.store.state.queue == "5.1")
    await harness.store.send(.stop)
  }

  /// An answer without the queue replaces the saved one, and with another source failing the tab says «Не вдалося
  /// оновити»: the old schedule neither stays nor comes back after a relaunch, though the queue may not be gone.
  @Test
  func anAnswerWithoutTheQueueReplacesTheSavedOne() async throws {
    let yasno = "https://app.yasno.ua/api/blackout-service/public/shutdowns/regions/3/dsos/301/planned-outages"
    let mirror = "https://raw.githubusercontent.com/uapowerguardkit/outage-data-ua/main/data/dnipro.json"
    let harness = Harness(region: "dnipropetrovsk", queue: "5.1")
    try harness.answer(yasno, fixture: "yasno-dnipro-301.json")
    await harness.start()
    #expect(harness.store.state.schedule?.source == .yasno(region: 3, dso: 301))

    // DTEK Dnipro renumbers: YASNO answers without 5.1, and the mirror fails.
    var queues = try #require(try JSONSerialization.jsonObject(with: fixture("yasno-dnipro-301.json")) as? [String: Any])
    queues["5.1"] = nil
    harness.answer(yasno, body: try JSONSerialization.data(withJSONObject: queues))
    harness.answer(mirror, 503)
    await harness.store.send(.refresh)
    await harness.store.receive(\.roundEnded)
    #expect(harness.store.state.schedule == nil)
    #expect(harness.store.state.lastRound == .failed)
    #expect(harness.store.state.goneQueue == nil)
    await harness.store.send(.stop)

    // Relaunched offline: no saved answer has the queue.
    let relaunched = Harness(region: "dnipropetrovsk", queue: "5.1")
    relaunched.files.setValue(harness.files.value)
    await relaunched.start()
    #expect(relaunched.store.state.schedule == nil)
    #expect(relaunched.store.state.lastRound == .failed)
    await relaunched.store.send(.stop)
  }

  /// The tab's headline and the widget say why a day has no periods to draw: the first round under way, then a failed
  /// one with nothing saved, emergency outages instead of the schedule, a day the source has none for.
  @Test
  func aDayWithoutPeriodsSaysWhy() async throws {
    let today = KyivDay(recorded)
    let kyiv = Harness(region: "kyiv", queue: "1.1")
    #expect(kyiv.store.state.headline(today) == .updating)
    await kyiv.start()
    #expect(kyiv.store.state.headline(today) == .couldNotUpdate)
    try kyiv.answer("https://app.yasno.ua/", fixture: "yasno-kyiv-902-emergency.json")
    await kyiv.store.send(.refresh)
    await kyiv.store.receive(\.roundEnded)
    #expect(kyiv.store.state.headline(today) == .emergency)
    await kyiv.store.send(.stop)

    let poltava = Harness()
    try poltava.answerPOE()
    await poltava.start()
    #expect(poltava.store.state.headline(today) == .schedule)
    // POE hasn't published tomorrow.
    #expect(poltava.store.state.headline(today.next) == .noSchedule)
    await poltava.store.send(.stop)
  }

  /// A source's answer is saved; the next request asks whether it changed, and a 304 reads the saved one again: past
  /// midnight, the new day's tomorrow comes from it.
  @Test
  func notModifiedReadsTheSavedAnswerAgain() async throws {
    let harness = Harness(region: "kyiv-oblast", queue: "1.1")
    let mirror = "https://raw.githubusercontent.com/uapowerguardkit/outage-data-ua/main/data/kyiv-region.json"
    let today = KyivDay(recorded)
    let evening = try #require(today.time(23 * 60 + 50))
    harness.now.setValue(evening)
    harness.answer(mirror, headers: ["ETag": #"W/"one""#], body: threeDays(from: today))
    await harness.start()
    #expect(harness.store.state.schedule?.days.map(\.day) == [today, today.next])
    #expect(harness.requests(to: mirror).last?.headers["If-None-Match"] == nil)

    harness.answer(mirror, 304)
    await harness.pass(minutes: 15)
    await harness.store.receive(\.roundEnded)
    #expect(harness.requests(to: mirror).last?.headers["If-None-Match"] == #"W/"one""#)
    #expect(harness.store.state.schedule?.days.map(\.day) == [today.next, today.next.next])
    #expect(harness.store.state.schedule?.fetched == evening + 15 * 60)
    await harness.store.send(.stop)
  }

  /// outage-data-ua's file of queue 1.1, on all day for three days from `day`.
  private func threeDays(from day: KyivDay) -> Data {
    let hours = (1...24).map { #""\#($0)": "yes""# }.joined(separator: ", ")
    let days = [day, day.next, day.next.next].map { #""\#(Int($0.start.timeIntervalSince1970))": {"GPV1.1": {\#(hours)}}"# }
    return Data(#"{"fact": {"data": {\#(days.joined(separator: ", "))}}}"#.utf8)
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
    #expect(harness.store.state.keepsStaleSchedule)
    await harness.store.send(.stop)
  }

  /// After two nights asleep, offline: the schedule saved then lacks today, so the headline says the round is under
  /// way, then that it failed, never that the operator published none.
  @Test
  func aFailedRoundOnADayTheSavedScheduleLacksSaysSo() async throws {
    let earlier = Harness()
    try earlier.answerPOE()
    await earlier.start()
    await earlier.store.send(.stop)

    let harness = Harness()
    harness.files.setValue(earlier.files.value)
    let later = KyivDay(recorded).next.next
    let morning = try #require(later.time(9 * 60))
    harness.now.setValue(morning)
    await harness.store.send(.start)
    await harness.store.receive(\.lastGoodLoaded)
    #expect(harness.store.state.schedule?.fetched == recorded)
    #expect(harness.store.state.headline(later) == .updating)
    await harness.store.receive(\.roundEnded)
    #expect(harness.store.state.lastRound == .failed)
    #expect(harness.store.state.headline(later) == .couldNotUpdate)
    await harness.store.send(.stop)
  }
}

extension Data {
  /// A Svitlobot week of 1.1 as 5.1's.
  fileprivate func replacingGroup() -> Data {
    Data(String(decoding: self, as: UTF8.self).replacingOccurrences(of: #""group": "1.1""#, with: #""group": "5.1""#).utf8)
  }
}
