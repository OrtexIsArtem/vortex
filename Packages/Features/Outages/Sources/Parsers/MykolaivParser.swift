import Foundation

/// Mykolaivoblenergo's API.
/// - `schedule/active`: each day in force, from its Kyiv midnight (in UTC), with its outages by half-hour (1…48) and
///   queue id. A half-hour without one is on; OFF and SURE_OFF are off, PROBABLY_OFF maybe.
/// - `outage-queue/by-type/3`: the ids of the schedule's queues by name.
enum MykolaivParser {
  static func reading(schedules: Data, queues: Data, queue: String) throws -> Reading {
    guard let id = try decode([Queue].self, from: queues).first(where: { $0.name == queue })?.id else {
      throw ScheduleError.unknownQueue(queue)
    }
    let schedules = try decode([Schedule].self, from: schedules)
    let days = try schedules.map { schedule in
      guard let from = isoDate(schedule.from), KyivDay(from).start == from else {
        throw ScheduleError.unreadable("a day from \(schedule.from)")
      }
      var slots = Array(repeating: SlotState.on, count: ScheduleDay.slotCount)
      for outage in schedule.series where outage.queue == id {
        guard (1...ScheduleDay.slotCount).contains(outage.halfHour) else {
          throw ScheduleError.unreadable("a half-hour \(outage.halfHour)")
        }
        slots[outage.halfHour - 1] = switch outage.type {
        case "OFF", "SURE_OFF": .off
        case "PROBABLY_OFF": .maybe
        default: throw ScheduleError.unreadable("an outage \(outage.type)")
        }
      }
      return ScheduleDay(KyivDay(from), .published, slots: slots)
    }
    return Reading(days: days, updated: schedules.flatMap(\.series).compactMap { $0.updatedAt.flatMap(isoDate) }.max())
  }

  private struct Queue: Decodable {
    let id: Int
    /// "5.1".
    let name: String
  }

  private struct Schedule: Decodable {
    /// "2026-12-01T22:00:00.000000Z".
    let from: String
    let series: [Outage]
  }

  private struct Outage: Decodable {
    let halfHour: Int
    let queue: Int
    let type: String
    let updatedAt: String?

    private enum CodingKeys: String, CodingKey {
      case halfHour = "time_series_id"
      case queue = "outage_queue_id"
      case type
      case updatedAt = "updated_at"
    }
  }
}
