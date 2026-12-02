import Foundation

/// A stretch of real time in one state: half-hours in a row that read the same.
struct Period: Equatable, Sendable {
  let state: SlotState
  let start: Date
  let end: Date
}

extension OutageSchedule {
  /// The state at `date`, read off Kyiv's wall clock: unknown on a day the schedule doesn't have.
  func state(at date: Date) -> SlotState {
    day(KyivDay(date))?.slots[Kyiv.slot(of: date)] ?? .unknown
  }

  /// The periods in real time from the one `date` falls in to the end of the schedule's last day: empty when the
  /// schedule doesn't have `date`'s day.
  func periods(from date: Date) -> [Period] {
    var periods: [Period] = []
    var day = KyivDay(date)
    while let schedule = self.day(day) {
      for (start, slot) in Kyiv.halfHours(of: day) {
        let state = schedule.slots[slot]
        let end = start + Kyiv.halfHour
        if let last = periods.last, last.state == state {
          periods[periods.count - 1] = Period(state: state, start: last.start, end: end)
        } else {
          periods.append(Period(state: state, start: start, end: end))
        }
      }
      day = day.next
    }
    return Array(periods.drop { $0.end <= date })
  }

  /// The power's next change after `date`, as the period it begins: while on, the first off, maybe or unknown; while
  /// off or maybe, the first on or unknown. Past the schedule's last day is unknown, with no end. Nil while the state
  /// is unknown.
  func nextChange(after date: Date) -> Period? {
    let periods = periods(from: date)
    guard let now = periods.first, now.state != .unknown else { return nil }
    let ends: Set<SlotState> = now.state == .on ? [.off, .maybe, .unknown] : [.on, .unknown]
    return periods.dropFirst().first { ends.contains($0.state) }
      ?? Period(state: .unknown, start: periods[periods.count - 1].end, end: .distantFuture)
  }
}
