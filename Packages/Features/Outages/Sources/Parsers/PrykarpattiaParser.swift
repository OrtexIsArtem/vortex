import Foundation

/// Prykarpattiaoblenergo's `schedule-by-queue`: the days it has, each with the queue's outages from "from" to "to"
/// (status 1); the rest of a day is on. It adds tomorrow in the evening.
enum PrykarpattiaParser {
  static func reading(_ data: Data, queue: String) throws -> Reading {
    let days = try decode([Day].self, from: data)
    return Reading(
      days: try days.map { day in
        guard let date = KyivDay(dotted: day.eventDate) else { throw ScheduleError.unreadable("a date \(day.eventDate)") }
        guard let outages = day.queues[queue] else { throw ScheduleError.unknownQueue(queue) }
        let intervals = try outages.map { outage in
          guard outage.status == 1 else { throw ScheduleError.unreadable("an outage of status \(outage.status)") }
          return try interval("\(outage.from)-\(outage.to)")
        }
        return ScheduleDay(date, .published, slots: try slots(off: intervals))
      },
      // When the day was drawn up, and when its last change was approved.
      updated: days.flatMap { [$0.createdAt, $0.scheduleApprovedSince] }.compactMap { $0.flatMap(Kyiv.date(dotted:)) }.max()
    )
  }

  private struct Day: Decodable {
    /// "02.12.2026".
    let eventDate: String
    let queues: [String: [Outage]]
    /// "01.12.2026 21:07".
    let createdAt: String?
    let scheduleApprovedSince: String?
  }

  private struct Outage: Decodable {
    /// "22:00"; "00:00" ends the day.
    let from: String
    let to: String
    let status: Int
  }
}
