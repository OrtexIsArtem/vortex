import Foundation

/// Chernivtsioblenergo's `shutdowns` page: its date in `#gsv_t`, and for each group 1…12 a `#infN` of 48 half-hours,
/// <u> on, <o> off, <s> "possibly powered". The page for tomorrow (`?next`) is today's again until tomorrow is out.
enum ChernivtsiParser {
  static func reading(today: Data, next: Data, group: String) throws -> Reading {
    let first = try day(today, group: group)
    let second = try day(next, group: group)
    return Reading(days: second.day == first.day ? [first] : [first, second])
  }

  private static func day(_ data: Data, group: String) throws -> ScheduleDay {
    let page = try text(of: data)
    guard let date = page.slice(from: #"id="gsv_t""#, to: "</div>")?.slice(from: "<b>", to: "</b>"),
          let day = KyivDay(dotted: date)
    else { throw ScheduleError.unreadable("no date") }
    guard let cells = page.slice(from: #"id="inf\#(group)""#, to: "</div>") else { throw ScheduleError.unknownQueue(group) }
    let slots = try cells.slices(from: "<", to: ">").filter { !$0.hasPrefix("/") }.map { tag -> SlotState in
      switch tag {
      case "u": .on
      case "o": .off
      case "s": .maybe
      default: throw ScheduleError.unreadable("a cell <\(tag)>")
      }
    }
    return ScheduleDay(day, .published, slots: slots)
  }
}
