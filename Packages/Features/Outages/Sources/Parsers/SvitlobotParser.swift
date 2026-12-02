import Foundation

/// A group's week in Svitlobot's timetables: each day's 24 hours, 0 on, 1 off, 2 off for the first half, 3 off for the
/// second; a day not out yet, or an hour, is null. Svitlobot writes an operator's "maybe" as off.
enum SvitlobotParser {
  static func reading(_ data: Data, queue: String) throws -> Reading {
    let week = try decode(Week.self, from: data)
    guard week.group == queue else { throw ScheduleError.unknownQueue(queue) }
    return Reading(
      days: try week.days.map { day in
        guard let date = KyivDay(iso: day.date) else { throw ScheduleError.unreadable("a date \(day.date)") }
        guard let hours = day.slots else { return ScheduleDay(date, .unknown) }
        return ScheduleDay(date, .published, slots: try hours.flatMap(halves))
      },
      updated: (week.sourceUpdatedAt ?? week.updatedAt).flatMap(isoDate)
    )
  }

  private struct Week: Decodable {
    let group: String
    let days: [Day]
    /// When its source last changed, then when Svitlobot last wrote it: "2026-12-01T20:49:06+02:00".
    let sourceUpdatedAt: String?
    let updatedAt: String?

    private enum CodingKeys: String, CodingKey {
      case group, days
      case sourceUpdatedAt = "source_updated_at"
      case updatedAt = "updated_at"
    }
  }

  private struct Day: Decodable {
    /// "2026-12-02".
    let date: String
    let slots: [Int?]?
  }

  private static func halves(_ hour: Int?) throws -> [SlotState] {
    switch hour {
    case 0: [.on, .on]
    case 1: [.off, .off]
    case 2: [.off, .on]
    case 3: [.on, .off]
    case nil: [.unknown, .unknown]
    case let hour?: throw ScheduleError.unreadable("an hour \(hour)")
    }
  }
}
