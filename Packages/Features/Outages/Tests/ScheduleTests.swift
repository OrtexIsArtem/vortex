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
    #expect(published.nextChange(after: recorded) == Period(state: .unknown, start: today.next.start, end: .distantFuture))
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
      schedule.nextChange(after: change - 15 * 60)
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
    #expect(schedule.nextChange(after: change - 45 * 60) == Period(state: .on, start: change + 3600, end: day.next.start))
    #expect(schedule.nextChange(after: change + 15 * 60) == Period(state: .on, start: change + 3600, end: day.next.start))
    #expect(schedule.periods(from: change - 45 * 60).first == Period(state: .off, start: change - 3600, end: change + 3600))
  }

  @Test
  func nextChangeCountsToTheFirstDifferentSlot() throws {
    let at = { (slot: Int) in today.start + TimeInterval(slot) * Kyiv.halfHour }
    let slots = [SlotState](pattern: "..XX~..~X?" + String(repeating: ".", count: 38))
    let schedule = try schedule([ScheduleDay(today, .published, slots: slots)])
    // On: to the first off or maybe.
    #expect(schedule.nextChange(after: at(0)) == Period(state: .off, start: at(2), end: at(4)))
    #expect(schedule.nextChange(after: at(5)) == Period(state: .maybe, start: at(7), end: at(8)))
    // Off: past the maybe, to the first on.
    #expect(schedule.nextChange(after: at(2) + 60) == Period(state: .on, start: at(5), end: at(7)))
    // Off into unknown: the count ends there.
    #expect(schedule.nextChange(after: at(8)) == Period(state: .unknown, start: at(9), end: at(10)))
    // Unknown: no count.
    #expect(schedule.nextChange(after: at(9)) == nil)
    // On to the day's end, without tomorrow: the schedule ends there.
    #expect(schedule.nextChange(after: at(20)) == Period(state: .unknown, start: today.next.start, end: .distantFuture))
    #expect(schedule.periods(from: at(2) + 60).first == Period(state: .off, start: at(2), end: at(4)))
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
      schedule.nextChange(after: tenPM) == Period(state: .on, start: today.next.start + 4 * Kyiv.halfHour, end: today.next.next.start)
    )
    #expect(schedule.periods(from: tenPM).first == Period(state: .off, start: tenPM, end: today.next.start + 4 * Kyiv.halfHour))
  }
}
