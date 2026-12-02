import Foundation

/// Zhytomyroblenergo's `api-schedule.php` for one queue: each day's 48 half-hours in order, "white" on and "red" off.
enum ZTOEParser {
  static func reading(_ data: Data, queue: String) throws -> Reading {
    let halfHours = try decode([HalfHour].self, from: data)
    guard !halfHours.isEmpty else { throw ScheduleError.unreadable("no half-hours") }
    guard halfHours.allSatisfy({ "\($0.cherga).\($0.pidcherga)" == queue }) else { throw ScheduleError.unknownQueue(queue) }
    var days: [ScheduleDay] = []
    var rest = halfHours[...]
    while let date = rest.first?.date {
      let day = rest.prefix { $0.date == date }
      rest = rest.dropFirst(day.count)
      guard let kyivDay = KyivDay(dotted: date) else { throw ScheduleError.unreadable("a date \(date)") }
      let slots = try day.enumerated().map { index, halfHour in
        let span = try interval(halfHour.span)
        guard span.start == index * 30, span.end == span.start + 30 else {
          throw ScheduleError.unreadable("half-hour \(index) of \(date) is \(halfHour.span)")
        }
        return try state(halfHour.color)
      }
      days.append(ScheduleDay(kyivDay, .published, slots: slots))
    }
    return Reading(days: days)
  }

  private struct HalfHour: Decodable {
    let cherga: String
    let pidcherga: String
    /// "02.12.2026".
    let date: String
    /// "23:30-24:00".
    let span: String
    let color: String
  }

  private static func state(_ color: String) throws -> SlotState {
    switch color {
    case "white": .on
    case "red": .off
    default: throw ScheduleError.unreadable("a color \(color)")
    }
  }
}
