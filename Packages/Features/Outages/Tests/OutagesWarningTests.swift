import ComposableArchitecture
import Foundation
import Testing
import VortexCore
import VortexPlatform

@testable import FeatureOutages

/// The notch and the notification before an outage, both off at first, and the times outside Kyiv's.
@MainActor
struct OutagesWarningTests {
  /// Poltava's 5.1 on 2 December 2026, by POE: off 12:00–15:30, maybe until 16:00, on until 18:00, off 18:00–21:00.
  func harness(notch: Bool = false, notify: Bool = false, timeZone: TimeZone = Kyiv.timeZone) throws -> Harness {
    let harness = Harness(timeZone: timeZone)
    try harness.answerPOE()
    harness.store.state.$settings.withLock {
      $0.showsInNotch = notch
      $0.notifies = notify
    }
    return harness
  }

  @Test
  func notchShowsOffUntilAndFlashes10MinutesBefore() async throws {
    let harness = try harness(notch: true)
    await harness.start()
    @Shared(.notchIndicators) var indicators
    #expect(indicators[OutagesFeature.id]?.leading == [.symbol("bolt.slash")])
    #expect(indicators[OutagesFeature.id]?.trailing.first.map(Self.text)?.contains("15:30") == true)
    #expect(indicators[OutagesFeature.id]?.priority == .situation)

    // 17:50, ten minutes before the next outage: one flash, and no ears while the power is on.
    await harness.pass(minutes: 5 * 60 + 30)
    #expect(indicators[OutagesFeature.id]?.leading == [])
    #expect(indicators[OutagesFeature.id]?.flash == 1)
    await harness.pass(minutes: 9)
    #expect(indicators[OutagesFeature.id]?.flash == 1)
    // 18:00: off until 21:00.
    await harness.pass(minutes: 1)
    #expect(indicators[OutagesFeature.id]?.leading == [.symbol("bolt.slash")])
    #expect(indicators[OutagesFeature.id]?.trailing.first.map(Self.text)?.contains("21:00") == true)
    #expect(indicators[OutagesFeature.id]?.flash == 1)

    await harness.store.send(.notchToggled(false))
    #expect(indicators[OutagesFeature.id] == nil)
    await harness.store.send(.stop)
  }

  @Test
  func notchIsOffAtFirst() async throws {
    let harness = try harness()
    await harness.start()
    @Shared(.notchIndicators) var indicators
    #expect(indicators[OutagesFeature.id] == nil)
    await harness.store.send(.stop)
  }

  @Test
  func notifies10MinutesBeforeOffOnceAndNeverForMaybe() async throws {
    let harness = try harness(notify: true)
    await harness.start()
    // 15:20, ten minutes before a maybe: nothing. 17:50, ten minutes before an outage: one notification.
    await harness.pass(minutes: 3 * 60)
    #expect(harness.posted.value.isEmpty)
    await harness.pass(minutes: 2 * 60 + 30)
    #expect(harness.posted.value.count == 1)
    #expect(harness.posted.value.first?.hasPrefix(OutagesFeature.warningID + ": ") == true)
    #expect(harness.posted.value.first?.contains("18:00") == true && harness.posted.value.first?.contains("21:00") == true)
    // The ticks of the next minutes warn of the same outage no more.
    await harness.pass(minutes: 9)
    #expect(harness.posted.value.count == 1)
    await harness.store.send(.stop)
  }

  /// One warning per outage, a relaunch included: the outage warned of is kept with the settings, so a relaunch in the
  /// ten minutes before it neither notifies nor flashes again.
  @Test
  func aRelaunchDoesntWarnAgain() async throws {
    let first = try harness(notch: true, notify: true)
    await first.start()
    // 17:50, ten minutes before the 18:00 outage.
    await first.pass(minutes: 5 * 60 + 30)
    #expect(first.posted.value.count == 1)
    await first.store.send(.stop)

    // Relaunched at 17:52, on the same settings and saved answers.
    let relaunched = try harness(notch: true, notify: true)
    relaunched.files.setValue(first.files.value)
    relaunched.now.setValue(first.now.value + 2 * 60)
    await relaunched.start()
    #expect(relaunched.posted.value.isEmpty)
    #expect(relaunched.store.state.flashes == 0)
    await relaunched.store.send(.stop)
  }

  /// The yellow before an outage may bring it forward: while possible outages show, the warning comes ten minutes before
  /// the yellow and says it may start then; once, the outage's own ten minutes included.
  @Test
  func aYellowBeforeAnOutageWarnsBeforeItWhilePossibleOutagesShow() async throws {
    let harness = try await yellowBeforeAnOutage(showsPossibleOutages: true)
    @Shared(.notchIndicators) var indicators
    // 12:50, ten minutes before the yellow: the outage, 13:30 to 15:00, possibly from 13:00.
    await harness.pass(minutes: 30)
    #expect(harness.posted.value.count == 1)
    let posted = try #require(harness.posted.value.first)
    #expect(posted.contains("13:30") && posted.contains("15:00") && posted.contains("13:00"))
    #expect(indicators[OutagesFeature.id]?.flash == 1)
    // 13:20, ten minutes before the outage: warned of already.
    await harness.pass(minutes: 30)
    #expect(harness.posted.value.count == 1)
    #expect(indicators[OutagesFeature.id]?.flash == 1)
    await harness.store.send(.stop)
  }

  /// Hidden, the yellow is power on: the warning comes ten minutes before the outage, as before any other.
  @Test
  func aYellowBeforeAnOutageWarnsOfTheOutageWhilePossibleOutagesAreHidden() async throws {
    let harness = try await yellowBeforeAnOutage(showsPossibleOutages: false)
    @Shared(.notchIndicators) var indicators
    // 12:50: nothing. 13:20: the outage, 13:30 to 15:00, without the yellow's 13:00.
    await harness.pass(minutes: 30)
    #expect(harness.posted.value.isEmpty)
    #expect(indicators[OutagesFeature.id]?.flash == 0)
    await harness.pass(minutes: 30)
    #expect(harness.posted.value.count == 1)
    let posted = try #require(harness.posted.value.first)
    #expect(posted.contains("13:30") && posted.contains("15:00") && !posted.contains("13:00"))
    #expect(indicators[OutagesFeature.id]?.flash == 1)
    await harness.store.send(.stop)
  }

  /// Started at 12:20 with both warnings on, on a schedule that is on to 13:00, the yellow till 13:30, then off till
  /// 15:00.
  func yellowBeforeAnOutage(showsPossibleOutages: Bool) async throws -> Harness {
    let today = KyivDay(recorded)
    let slots = [SlotState](pattern: String(repeating: ".", count: 26) + "~XXX" + String(repeating: ".", count: 18))
    let schedule = try OutageSchedule(
      Reading(days: [ScheduleDay(today, .published, slots: slots)]), queue: "5.1", source: .poe, fetched: recorded
    )
    let harness = Harness(schedule: schedule)
    harness.store.state.$settings.withLock {
      $0.showsPossibleOutages = showsPossibleOutages
      $0.showsInNotch = true
      $0.notifies = true
    }
    await harness.store.send(.start)
    await harness.store.receive(\.roundEnded)
    return harness
  }

  /// An end on the next day says so, where "until 04:00" alone would read as today's: the notification and the notch of
  /// an outage past midnight. Midnight ends the day before it: "24:00" is today's.
  @Test
  func anEndOnTheNextDayNamesIt() async throws {
    let today = KyivDay(recorded)
    let evening = try #require(today.time(19 * 60 + 50))
    #expect(try #require(today.time(17 * 60)).kyivEnd(seenAt: evening) == "17:00")
    #expect(today.next.start.kyivEnd(seenAt: evening) == "24:00")
    let end = try #require(today.next.time(4 * 60)).kyivEnd(seenAt: evening)
    #expect(end != "04:00" && end.contains("04:00"))

    // Off from 20:00 to 04:00 tomorrow.
    let off = String(repeating: "X", count: 8)
    let schedule = try OutageSchedule(
      Reading(days: [
        ScheduleDay(today, .published, slots: [SlotState](pattern: String(repeating: ".", count: 40) + off)),
        ScheduleDay(today.next, .published, slots: [SlotState](pattern: off + String(repeating: ".", count: 40))),
      ]),
      queue: "5.1", source: .poe, fetched: evening
    )
    let harness = Harness(schedule: schedule)
    harness.now.setValue(evening)
    harness.store.state.$settings.withLock {
      $0.showsInNotch = true
      $0.notifies = true
    }
    await harness.store.send(.start)
    await harness.store.receive(\.roundEnded)
    await harness.pass(minutes: 10)
    #expect(harness.posted.value.count == 1)
    #expect(harness.posted.value.first?.contains(end) == true)
    @Shared(.notchIndicators) var indicators
    #expect(indicators[OutagesFeature.id]?.trailing.first.map(Self.text)?.contains(end) == true)
    await harness.store.send(.stop)
  }

  @Test
  func timesAreLabelledOutsideKyivTime() async throws {
    let kyiv = try harness(notch: true)
    await kyiv.start()
    let kyivText = kyiv.store.state.indicator?.trailing
    #expect(kyiv.store.state.readsKyivTime)
    await kyiv.store.send(.stop)

    // Bucharest reads Kyiv's time all year.
    let bucharest = try harness(notch: true, timeZone: TimeZone(identifier: "Europe/Bucharest")!)
    await bucharest.start()
    #expect(bucharest.store.state.readsKyivTime)
    #expect(bucharest.store.state.indicator?.trailing == kyivText)
    await bucharest.store.send(.stop)

    let newYork = try harness(notch: true, timeZone: TimeZone(identifier: "America/New_York")!)
    await newYork.start()
    #expect(!newYork.store.state.readsKyivTime)
    // The notch's "until 15:30" says it's Kyiv's 15:30.
    let newYorkText = try #require(newYork.store.state.indicator?.trailing.first.map(Self.text))
    #expect(newYorkText.contains("15:30"))
    #expect(newYork.store.state.indicator?.trailing != kyivText)
    await newYork.store.send(.stop)
  }

  /// The text of an ear's item.
  static func text(_ item: NotchIndicator.Item) -> String {
    if case let .text(text) = item { text } else { "" }
  }
}
