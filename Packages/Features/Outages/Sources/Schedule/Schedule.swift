import Foundation

/// Power in one half-hour of a queue's schedule.
enum SlotState: Hashable, Sendable {
  case on
  case off
  /// Switching, or the operator's "may be off".
  case maybe
  /// Nothing published: never drawn or counted as on.
  case unknown
}

/// One Kyiv day of a queue's schedule.
struct ScheduleDay: Equatable, Sendable {
  enum Status: Equatable, Sendable {
    case published
    /// The operator hasn't published the day yet.
    case waiting
    /// The operator says nothing is planned.
    case noOutages
    /// Emergency outages instead of the schedule.
    case emergency
    /// The source has no schedule for the day.
    case unknown
  }

  let day: KyivDay
  let status: Status
  /// Slot i covers Kyiv wall-clock minutes [30·i, 30·i + 30).
  let slots: [SlotState]

  /// Only a published day keeps the slots given. A day with no outages is on all day; any other is unknown all day, so
  /// a day that is waiting is never drawn as on.
  init(_ day: KyivDay, _ status: Status, slots: [SlotState] = []) {
    self.day = day
    self.status = status
    self.slots = switch status {
    case .published: slots
    case .noOutages: Array(repeating: .on, count: ScheduleDay.slotCount)
    case .waiting, .emergency, .unknown: Array(repeating: .unknown, count: ScheduleDay.slotCount)
    }
  }

  static let slotCount = 48
}

/// What a source's answer says about one queue, before it is checked.
struct Reading: Sendable {
  var days: [ScheduleDay]
  /// When the operator last changed the schedule, by the source's own stamp.
  var updated: Date?
  /// The source's emergency notice, word for word.
  var notice: String?
}

/// Why a source's answer isn't used: the next source is tried.
enum ScheduleError: Error, Equatable {
  /// Not in the shape the source gives: changed, cut short, or an error page.
  case unreadable(String)
  /// The answer has no such queue. When no source has it, the operator has renumbered its queues.
  case unknownQueue(String)
  /// A day of the answer doesn't have 48 half-hours.
  case wrongSlotCount(Int)
  /// The answer has no schedule for today in Kyiv: it is stale.
  case noToday
}

/// A queue's schedule from one source, checked: what the tab, the widget and the notch show.
struct OutageSchedule: Equatable, Sendable {
  let queue: String
  /// Today in Kyiv when it was fetched, then tomorrow when the source has it.
  private(set) var days: [ScheduleDay]
  let source: Source
  /// When the operator last changed it, by the source's own stamp; nil when the source has none.
  let updated: Date?
  let fetched: Date
  /// The source's emergency notice, word for word.
  let notice: String?

  /// Checks a reading: every day has 48 half-hours, a day comes once, and today is there. Days other than today and
  /// tomorrow are left out, as a source's week is. Anything else throws, and the next source is tried.
  init(_ reading: Reading, queue: String, source: Source, fetched: Date) throws {
    if let day = reading.days.first(where: { $0.slots.count != ScheduleDay.slotCount }) {
      throw ScheduleError.wrongSlotCount(day.slots.count)
    }
    guard Set(reading.days.map(\.day)).count == reading.days.count else {
      throw ScheduleError.unreadable("a day comes twice")
    }
    let today = KyivDay(fetched)
    guard let todays = reading.days.first(where: { $0.day == today }) else { throw ScheduleError.noToday }
    self.queue = queue
    days = [todays] + reading.days.filter { $0.day == today.next }
    self.source = source
    updated = reading.updated
    self.fetched = fetched
    notice = reading.notice
  }

  /// The schedule of `day`, if the source gave it.
  func day(_ day: KyivDay) -> ScheduleDay? {
    days.first { $0.day == day }
  }

  /// The same schedule, its source's answers unchanged, fetched again at `date`: checked again, as a day may have begun.
  func fetchedAgain(at date: Date) throws -> OutageSchedule {
    try OutageSchedule(Reading(days: days, updated: updated, notice: notice), queue: queue, source: source, fetched: date)
  }

  /// What a stale schedule shows: never that the power is on. Its on half-hours, and a day said to have no outages, are
  /// unknown; off and maybe stay.
  var withoutPowerOn: OutageSchedule {
    var schedule = self
    schedule.days = days.map { day in
      switch day.status {
      case .published: ScheduleDay(day.day, .published, slots: day.slots.map { $0 == .on ? .unknown : $0 })
      case .noOutages: ScheduleDay(day.day, .unknown)
      case .waiting, .emergency, .unknown: day
      }
    }
    return schedule
  }
}

#if DEBUG
  extension [SlotState] {
    /// A day from a line of 48 characters, as previews, tests and QA write one: "." on, "X" off, "~" maybe, "?" unknown.
    init(pattern: String) {
      self = pattern.map { character in
        switch character {
        case ".": .on
        case "X": .off
        case "~": .maybe
        default: .unknown
        }
      }
    }

    var pattern: String {
      String(map { state -> Character in
        switch state {
        case .on: "."
        case .off: "X"
        case .maybe: "~"
        case .unknown: "?"
        }
      })
    }
  }
#endif
