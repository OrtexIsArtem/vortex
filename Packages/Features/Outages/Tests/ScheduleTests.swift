import Foundation
import Testing

@testable import FeatureOutages

/// What every source's answer must be to be shown, and how a schedule reads on Kyiv's clock.
struct ScheduleTests {
  let today = KyivDay(recorded)

  func schedule(_ days: [ScheduleDay], now: Date = recorded) throws -> OutageSchedule {
    try OutageSchedule(Reading(days: days), queue: "1.1", source: .poe, fetched: now)
  }

  // MARK: Validation

  @Test
  func rejects47Slots() throws {
    var halfHours = try JSONSerialization.jsonObject(with: fixture("ztoe-1.1.json")) as? [Any] ?? []
    halfHours.removeLast()
    let answer = try JSONSerialization.data(withJSONObject: halfHours)
    #expect(throws: ScheduleError.wrongSlotCount(47)) {
      try Source.ztoe.read([answer], queue: "1.1", now: recorded)
    }
  }

  /// A mirror that stopped yesterday is stale: the next source is tried.
  @Test
  func rejectsYesterday() throws {
    let tomorrow = recorded + 24 * 3600
    #expect(throws: ScheduleError.noToday) {
      try Source.oeOutageData(file: "Poltavaoblenergo").read([fixture("oe-poltava.json")], queue: "5.1", now: tomorrow)
    }
  }

  @Test
  func rejectsAnUnknownQueue() throws {
    let answers = [try fixture("poe-dynamicgpv-info.html"), try fixture("poe-dynamic-unloading-info.json")]
    #expect(throws: ScheduleError.unknownQueue("7.1")) {
      try Source.poe.read(answers, queue: "7.1", now: recorded)
    }
    #expect(throws: ScheduleError.unknownQueue("19.1")) {
      try Source.yasno(region: 3, dso: 301).read([fixture("yasno-dnipro-301.json")], queue: "19.1", now: recorded)
    }
  }

  @Test
  func rejectsADayTwice() {
    let day = ScheduleDay(today, .published, slots: Array(repeating: .on, count: 48))
    #expect(throws: ScheduleError.unreadable("a day comes twice")) { try schedule([day, day]) }
  }

  /// Khmelnytskyi's stamp is in the future: the schedule was updated when it came at the latest, and ages from then.
  @Test
  func updatedIsNeverAfterTheFetch() throws {
    let day = ScheduleDay(today, .published, slots: Array(repeating: .on, count: 48))
    let ahead = try OutageSchedule(Reading(days: [day], updated: recorded + 3600), queue: "1.1", source: .poe, fetched: recorded)
    #expect(ahead.updated == recorded)
    let behind = try OutageSchedule(Reading(days: [day], updated: recorded - 3600), queue: "1.1", source: .poe, fetched: recorded)
    #expect(behind.updated == recorded - 3600)
  }

  /// A notice is the source's of the day it answered: it shows that day only, not on tomorrow, nor once that's today.
  @Test
  func aNoticeIsItsDaysOnly() throws {
    let days = [ScheduleDay(today, .published, slots: Array(repeating: .on, count: 48)), ScheduleDay(today.next, .waiting)]
    let notice = Notice(text: "ГАВ з 00:00 по 23:59", isEmergency: true)
    let schedule = try OutageSchedule(Reading(days: days, notice: notice), queue: "5.1", source: .poe, fetched: recorded)
    #expect(schedule.notice(on: today) == notice)
    #expect(schedule.notice(on: today.next) == nil)
  }

  @Test
  func waitingAndUnknownAreNeverOn() throws {
    let on = Array(repeating: SlotState.on, count: 48)
    for status in [ScheduleDay.Status.waiting, .unknown, .emergency] {
      let day = ScheduleDay(today, status, slots: on)
      #expect(day.slots == Array(repeating: .unknown, count: 48))
      let schedule = try schedule([day])
      #expect(schedule.state(at: recorded) == .unknown)
      #expect(schedule.nextChange(after: recorded) == nil)
    }
    // A day the schedule doesn't have is unknown too: past its last day, and a day it never had.
    let published = try schedule([ScheduleDay(today, .published, slots: on)])
    #expect(published.state(at: today.next.start + 3600) == .unknown)
    #expect(published.nextChange(after: recorded)?.period == Period(state: .unknown, start: today.next.start, end: .distantFuture))
  }

  // MARK: Kyiv time

  /// A Kyiv day is named on Kyiv's calendar whatever zone the style holds: Kyiv's midnight of 2 December is 23:00 on the
  /// 1st in Berlin, and SwiftUI's `Text(_:format:)`, which puts the Mac's zone in the style, named the 1st there.
  @Test
  func aDayIsNamedOnKyivsCalendarOutsideKyiv() throws {
    var berlin = Date.FormatStyle.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "en_US"))
    berlin.timeZone = try #require(TimeZone(identifier: "Europe/Berlin"))
    #expect(today.formatted(berlin) == "Wednesday, December 2")
  }

  /// The clocks' changes in 2026, by the zone itself: 29 March and 25 October today.
  static let transitions: [Date] = {
    var transitions: [Date] = []
    var after = Kyiv.calendar.date(from: DateComponents(year: 2026, month: 1, day: 1))!
    while transitions.count < 2, let next = Kyiv.timeZone.nextDaylightSavingTimeTransition(after: after) {
      transitions.append(next)
      after = next
    }
    return transitions
  }()

  @Test(.enabled(if: ScheduleTests.transitions.count == 2, "Kyiv's clocks don't change"))
  func springForwardSkipsTheMissingHour() throws {
    let change = Self.transitions[0]
    let day = KyivDay(change)
    // The wall clock jumps from the slot before the change to the one at it: those between never come.
    let before = Kyiv.slot(of: change - Kyiv.halfHour)
    let after = Kyiv.slot(of: change)
    let skipped = before + 1..<after
    try #require(skipped.count == 2)
    #expect(Kyiv.halfHours(of: day).count == 46)
    #expect(Kyiv.halfHours(of: day).allSatisfy { !skipped.contains($0.slot) })

    // Off in the skipped hour only: the power never goes off, and the next change is the first off after it.
    var slots = Array(repeating: SlotState.on, count: 48)
    for slot in skipped { slots[slot] = .off }
    slots[after + 2] = .off
    let schedule = try schedule([ScheduleDay(day, .published, slots: slots)], now: change)
    #expect(schedule.state(at: change - 60) == .on)
    #expect(schedule.state(at: change) == .on)
    #expect(
      schedule.nextChange(after: change - 15 * 60)?.period
        == Period(state: .off, start: change + 2 * Kyiv.halfHour, end: change + 3 * Kyiv.halfHour)
    )
  }

  @Test(.enabled(if: ScheduleTests.transitions.count == 2, "Kyiv's clocks don't change"))
  func fallBackRepeatsTheHour() throws {
    let change = Self.transitions[1]
    let day = KyivDay(change)
    // The hour before the change and the hour after it read the same two slots.
    let repeated = Kyiv.slot(of: change)..<Kyiv.slot(of: change) + 2
    #expect(Kyiv.slot(of: change - 3600) == repeated.lowerBound)
    #expect(Kyiv.slot(of: change - 15 * 60) == repeated.upperBound - 1)
    #expect(Kyiv.halfHours(of: day).count == 50)

    // Off in the repeated hour: both passes are off, and the power comes back an hour of real time later.
    var slots = Array(repeating: SlotState.on, count: 48)
    for slot in repeated { slots[slot] = .off }
    let schedule = try schedule([ScheduleDay(day, .published, slots: slots)], now: change)
    #expect(schedule.state(at: change - 45 * 60) == .off)
    #expect(schedule.state(at: change + 15 * 60) == .off)
    #expect(schedule.nextChange(after: change - 45 * 60)?.period == Period(state: .on, start: change + 3600, end: day.next.start))
    #expect(schedule.nextChange(after: change + 15 * 60)?.period == Period(state: .on, start: change + 3600, end: day.next.start))
    #expect(schedule.periods(from: change - 45 * 60).first == Period(state: .off, start: change - 3600, end: change + 3600))
  }

  @Test
  func nextChangeIsTheNextPeriod() throws {
    let schedule = try schedule("..XX.X?" + String(repeating: ".", count: 41))
    #expect(schedule.nextChange(after: at(0)) == Change(period: Period(state: .off, start: at(2), end: at(4)), possibly: nil))
    #expect(schedule.nextChange(after: at(2) + 60)?.period == Period(state: .on, start: at(4), end: at(5)))
    // Off into unknown: the count ends there.
    #expect(schedule.nextChange(after: at(5))?.period == Period(state: .unknown, start: at(6), end: at(7)))
    // Unknown: no count.
    #expect(schedule.nextChange(after: at(6)) == nil)
    // On to the day's end, without tomorrow: the schedule ends there.
    #expect(schedule.nextChange(after: at(20))?.period == Period(state: .unknown, start: today.next.start, end: .distantFuture))
    #expect(schedule.periods(from: at(2) + 60).first == Period(state: .off, start: at(2), end: at(4)))
  }

  // MARK: The yellow

  /// Off, the yellow, on: the power comes as the yellow starts, possibly as late as its end.
  @Test
  func theYellowAfterAnOutageMayDelayThePower() throws {
    let schedule = try schedule("XX~~" + String(repeating: ".", count: 44))
    #expect(halfHours(schedule.periods(from: at(0))) == ["off 0–2", "on 2–48 ~2–4"])
    #expect(schedule.nextChange(after: at(1))?.period.start == at(2))
    #expect(schedule.nextChange(after: at(1))?.possibly == at(4))
    // In the yellow, the power counts as on, to the day's end.
    #expect(schedule.state(at: at(3)) == .maybe)
    #expect(schedule.periods(from: at(3)).first?.state == .on)
  }

  /// On, the yellow, off: the power goes as the outage starts, possibly as early as the yellow.
  @Test
  func theYellowBeforeAnOutageMayBringItForward() throws {
    let schedule = try schedule("..~XX" + String(repeating: ".", count: 43))
    #expect(halfHours(schedule.periods(from: at(0))) == ["on 0–3 ~2–3", "off 3–5", "on 5–48"])
    #expect(schedule.nextChange(after: at(0)) == Change(period: Period(state: .off, start: at(3), end: at(5)), possibly: at(2)))
    // In the yellow, the outage is still to come; its possible start has passed.
    #expect(schedule.nextChange(after: at(2) + 60)?.period.start == at(3))
    #expect(schedule.nextChange(after: at(2) + 60)?.possibly == at(2))
  }

  /// On, the yellow, on: one period, the yellow inside it touching no change.
  @Test
  func theYellowBetweenTwoOnsIsInTheirPeriod() throws {
    let schedule = try schedule("..~..XX" + String(repeating: ".", count: 41))
    let periods = schedule.periods(from: at(0))
    #expect(halfHours(periods) == ["on 0–5 ~2–3", "off 5–7", "on 7–48"])
    #expect(periods[0].lateStart == nil && periods[0].earlyEnd == nil)
    #expect(schedule.nextChange(after: at(0)) == Change(period: periods[1], possibly: nil))
  }

  /// The yellow at both ends of an on period moves both its changes; one that fills a period moves neither.
  @Test
  func theYellowAtBothEndsOfAnOnPeriod() throws {
    let schedule = try schedule("X~~..~XX~X" + String(repeating: ".", count: 38))
    let periods = schedule.periods(from: at(0))
    #expect(halfHours(periods) == ["off 0–1", "on 1–6 ~1–3 ~5–6", "off 6–8", "on 8–9 ~8–9", "off 9–10", "on 10–48"])
    #expect(periods[1].lateStart == at(3) && periods[1].earlyEnd == at(5))
    #expect(schedule.nextChange(after: at(0))?.possibly == at(3))
    #expect(schedule.nextChange(after: at(3))?.possibly == at(5))
    // Off, the yellow alone, off: the power may not come at all, and no other time is given.
    #expect(periods[3].lateStart == nil && periods[3].earlyEnd == nil)
    #expect(schedule.nextChange(after: at(7))?.possibly == nil)
    #expect(schedule.nextChange(after: at(8))?.possibly == nil)
  }

  /// A yellow that has ended is no longer a possible outage: the period that holds now keeps the yellow still to come,
  /// which its note names. Poltava's 5.1 on 4 December: on 12:00–18:00 with the yellow at 12:00 and at 14:00.
  @Test
  func theYellowThatHasEndedIsDropped() throws {
    let schedule = try schedule("XXXXXXX............~XXXX~...~.......XXXX........")
    // 11:00: the next period keeps all of its own.
    #expect(halfHours(schedule.periods(from: at(22))).dropFirst().first == "on 24–36 ~24–25 ~28–29")
    // 12:10, in the first: the power may come as late as 12:30.
    #expect(halfHours(schedule.periods(from: at(24) + 600)).first == "on 24–36 ~24–25 ~28–29")
    #expect(schedule.periods(from: at(24) + 600).first?.lateStart == at(25))
    // 13:00, 13:50 and 14:10: that one has passed; the one at 14:00 is still to come, and stays while it lasts.
    for now in [at(26), at(27) + 1200, at(28) + 600] {
      let current = try #require(schedule.periods(from: now).first)
      #expect(halfHours([current]) == ["on 24–36 ~28–29"])
      #expect(current.lateStart == nil && current.earlyEnd == nil)
    }
    // 14:30: none is left.
    #expect(halfHours(schedule.periods(from: at(29))) == ["on 24–36", "off 36–40", "on 40–48"])
    // At both ends: once the yellow at the start has passed, the one before the outage stays till the outage.
    let both = try self.schedule("X~~..~XX~X" + String(repeating: ".", count: 38))
    #expect(halfHours(both.periods(from: at(3))).first == "on 1–6 ~5–6")
    #expect(both.periods(from: at(5) + 600).first?.earlyEnd == at(5))
  }

  /// The yellow runs on past midnight into tomorrow's: one stretch of it, the change on either side of midnight.
  @Test
  func theYellowRunsAcrossMidnight() throws {
    let evening = String(repeating: ".", count: 44)
    // Off till 23:30, then the yellow till 00:30: the power comes at 23:30, possibly as late as 00:30.
    let comingBack = try schedule(evening + "XXX~", tomorrow: "~" + String(repeating: ".", count: 47))
    #expect(comingBack.periods(from: at(46)).dropFirst().first?.possibleOutages == [DateInterval(start: at(47), end: at(49))])
    #expect(comingBack.nextChange(after: at(46))?.period.start == at(47))
    #expect(comingBack.nextChange(after: at(46))?.possibly == at(49))
    // On, then the yellow from 23:30 till 00:30, then off: the power goes at 00:30, possibly as early as 23:30.
    let goingOff = try schedule(evening + "...~", tomorrow: "~XX" + String(repeating: ".", count: 45))
    #expect(goingOff.nextChange(after: at(46))?.period.start == at(49))
    #expect(goingOff.nextChange(after: at(46))?.possibly == at(47))
  }

  /// Poltava's yellow follows each outage, so it may delay the power; Mykolaiv's comes before them too, so it may bring
  /// them forward.
  @Test
  func fixturesPeriodsHoldTheirYellow() throws {
    let poe = try Source.poe.read(
      [fixture("poe-dynamicgpv-info.html"), fixture("poe-dynamic-unloading-info.json")], queue: "5.1", now: recorded
    )
    #expect(
      halfHours(poe.periods(from: today.start))
        == ["on 0–12", "off 12–17", "on 17–24 ~17–18", "off 24–31", "on 31–36 ~31–32", "off 36–42", "on 42–48 ~42–43"]
    )
    // 12:20: off till 15:30, as the notch says, the power possibly as late as 16:00.
    #expect(poe.nextChange(after: recorded) == Change(period: poe.periods(from: recorded)[1], possibly: at(32)))
    #expect(poe.nextChange(after: recorded)?.period.start == at(31))

    let mykolaiv = try Source.mykolaiv.read(
      [fixture("mykolaiv-schedule-active.json"), fixture("mykolaiv-outage-queue-by-type-3.json")], queue: "1.1", now: recorded
    )
    #expect(
      halfHours(mykolaiv.periods(from: today.start))
        == ["on 0–17 ~16–17", "off 17–21", "on 21–31 ~21–23 ~30–31", "off 31–36", "on 36–45 ~36–37 ~44–45", "off 45–48"]
    )
    // 12:20: on till 15:30, possibly only till 15:00.
    #expect(mykolaiv.nextChange(after: recorded)?.period.start == at(31))
    #expect(mykolaiv.nextChange(after: recorded)?.possibly == at(30))
  }

  /// The start of today's half-hour `slot`; 48 and on are tomorrow's.
  func at(_ slot: Int) -> Date {
    today.start + TimeInterval(slot) * Kyiv.halfHour
  }

  /// Today's schedule from a line of 48 half-hours, as `[SlotState](pattern:)` reads it, and tomorrow's if given.
  func schedule(_ pattern: String, tomorrow: String? = nil) throws -> OutageSchedule {
    try schedule(
      [ScheduleDay(today, .published, slots: [SlotState](pattern: pattern))]
        + (tomorrow.map { [ScheduleDay(today.next, .published, slots: [SlotState](pattern: $0))] } ?? [])
    )
  }

  /// Periods by today's half-hours: "on 17–24 ~17–18", the yellow in it after each "~".
  func halfHours(_ periods: [Period]) -> [String] {
    let slot = { (date: Date) in Int((date.timeIntervalSince(today.start) / Kyiv.halfHour).rounded()) }
    return periods.map { period in
      (["\(period.state) \(slot(period.start))–\(slot(period.end))"] + period.possibleOutages.map { "~\(slot($0.start))–\(slot($0.end))" })
        .joined(separator: " ")
    }
  }

  @Test
  func countdownRunsIntoTomorrow() throws {
    let evening = [SlotState](pattern: String(repeating: ".", count: 44) + "XXXX")
    let morning = [SlotState](pattern: "XXXX" + String(repeating: ".", count: 44))
    let schedule = try schedule([
      ScheduleDay(today, .published, slots: evening), ScheduleDay(today.next, .published, slots: morning),
    ])
    let tenPM = today.start + 44 * Kyiv.halfHour
    #expect(
      schedule.nextChange(after: tenPM)?.period
        == Period(state: .on, start: today.next.start + 4 * Kyiv.halfHour, end: today.next.next.start)
    )
    #expect(schedule.periods(from: tenPM).first == Period(state: .off, start: tenPM, end: today.next.start + 4 * Kyiv.halfHour))
  }
}
