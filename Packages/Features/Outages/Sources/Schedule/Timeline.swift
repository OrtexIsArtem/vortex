import Foundation

/// A stretch of real time in one state: half-hours in a row that read the same, the yellow, a possible outage, as on.
struct Period: Equatable, Sendable {
  /// On, off or unknown: never maybe, which counts as on.
  let state: SlotState
  let start: Date
  var end: Date
  /// The yellow in an on period yet to end, in order: half-hours in a row when the power may be off.
  var possibleOutages: [DateInterval] = []

  /// The yellow at an on period's start, short of its end: the power comes possibly as late as the yellow's end.
  var lateStart: Date? {
    guard let first = possibleOutages.first, first.start == start, first.end < end else { return nil }
    return first.end
  }

  /// The yellow at an on period's end, short of its start: the power goes possibly as early as the yellow's start.
  var earlyEnd: Date? {
    guard let last = possibleOutages.last, last.end == end, last.start > start else { return nil }
    return last.start
  }
}

/// A change of the power by the schedule: the period it begins and, when the yellow touches it, when it may come
/// instead, the yellow's other edge: power on possibly as late as its end, off possibly as early as its start.
struct Change: Equatable, Sendable {
  let period: Period
  let possibly: Date?
}

extension Change {
  /// The change from `before` to `period`, which begins as `before` ends.
  init(to period: Period, from before: Period) {
    self.period = period
    possibly = switch period.state {
    case .on: period.lateStart
    case .off: before.earlyEnd
    case .maybe, .unknown: nil
    }
  }
}

extension OutageSchedule {
  /// The state at `date`, read off Kyiv's wall clock: unknown on a day the schedule doesn't have.
  func state(at date: Date) -> SlotState {
    day(KyivDay(date))?.slots[Kyiv.slot(of: date)] ?? .unknown
  }

  /// The periods in real time from the one `date` falls in to the end of the schedule's last day, the yellow in the on
  /// periods yet to end: one that has ended by `date` is no longer a possible outage. Empty when the schedule doesn't
  /// have `date`'s day.
  func periods(from date: Date) -> [Period] {
    var periods: [Period] = []
    var day = KyivDay(date)
    while let schedule = self.day(day) {
      for (start, slot) in Kyiv.halfHours(of: day) {
        let isPossibleOutage = schedule.slots[slot] == .maybe
        let state = isPossibleOutage ? .on : schedule.slots[slot]
        if periods.last?.state != state {
          periods.append(Period(state: state, start: start, end: start))
        }
        periods[periods.count - 1].append(DateInterval(start: start, duration: Kyiv.halfHour), isPossibleOutage: isPossibleOutage)
      }
      day = day.next
    }
    var ahead = Array(periods.drop { $0.end <= date })
    // Only the period `date` falls in can hold a yellow that has ended.
    if !ahead.isEmpty {
      ahead[0].possibleOutages.removeAll { $0.end <= date }
    }
    return ahead
  }

  /// The power's next change after `date`: while on, to off or unknown; while off, to on or unknown. Past the
  /// schedule's last day is unknown, with no end. Nil while the state is unknown.
  func nextChange(after date: Date) -> Change? {
    let periods = periods(from: date)
    guard let now = periods.first, now.state != .unknown else { return nil }
    return Change(to: periods.dropFirst().first ?? Period(state: .unknown, start: now.end, end: .distantFuture), from: now)
  }
}

extension Period {
  /// Takes in the half-hour that follows it, the yellow or not.
  fileprivate mutating func append(_ halfHour: DateInterval, isPossibleOutage: Bool) {
    end = halfHour.end
    guard isPossibleOutage else { return }
    if possibleOutages.last?.end == halfHour.start {
      possibleOutages[possibleOutages.count - 1].end = halfHour.end
    } else {
      possibleOutages.append(halfHour)
    }
  }
}
