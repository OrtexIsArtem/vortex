import Foundation

/// YASNO's `planned-outages`: every queue of one operator, today and tomorrow, as intervals in minutes from Kyiv
/// midnight, `Definite` off and `NotPlanned` on. A day's status says when it has no schedule to draw.
enum YASNOParser {
  static func reading(_ data: Data, queue: String) throws -> Reading {
    let queues = try decode([String: Queue].self, from: data)
    guard let schedule = queues[queue] else { throw ScheduleError.unknownQueue(queue) }
    return Reading(
      days: try [schedule.today, schedule.tomorrow].map(day),
      updated: schedule.updatedOn.flatMap(isoDate)
    )
  }

  private struct Queue: Decodable {
    let today: Day
    let tomorrow: Day
    let updatedOn: String?
  }

  private struct Day: Decodable {
    let slots: [Interval]
    let date: String
    let status: String
  }

  private struct Interval: Decodable {
    let start: Int
    let end: Int
    let type: String
  }

  private static func day(_ day: Day) throws -> ScheduleDay {
    guard let date = KyivDay(iso: day.date) else { throw ScheduleError.unreadable("a date \(day.date)") }
    return switch day.status {
    case "ScheduleApplies": ScheduleDay(date, .published, slots: try slots(day.slots))
    case "WaitingForSchedule": ScheduleDay(date, .waiting)
    case "NoOutages": ScheduleDay(date, .noOutages)
    case "EmergencyShutdowns": ScheduleDay(date, .emergency)
    default: throw ScheduleError.unreadable("a status \(day.status)")
    }
  }

  /// The half-hours the intervals cover; one none covers is unknown.
  private static func slots(_ intervals: [Interval]) throws -> [SlotState] {
    var slots = Array(repeating: SlotState.unknown, count: ScheduleDay.slotCount)
    for interval in intervals {
      let state: SlotState = switch interval.type {
      case "Definite": .off
      case "NotPlanned": .on
      default: throw ScheduleError.unreadable("a slot type \(interval.type)")
      }
      guard interval.start % 30 == 0, interval.end % 30 == 0, 0 <= interval.start, interval.start < interval.end,
            interval.end <= 24 * 60
      else { throw ScheduleError.unreadable("an interval of \(interval.start)–\(interval.end) min") }
      for slot in interval.start / 30..<interval.end / 30 {
        guard slots[slot] == .unknown else { throw ScheduleError.unreadable("two intervals over half-hour \(slot)") }
        slots[slot] = state
      }
    }
    return slots
  }
}
