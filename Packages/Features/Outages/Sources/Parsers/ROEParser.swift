import Foundation

/// Rivneoblenergo's `disconnections` page: a table with a column per sub-queue, in the order of its "Підчерга" row, and
/// a row per day, each cell the outages one per line ("14:00 - 18:00"), or "Очікується" while the day isn't out.
/// "Оновлено: 02.12.2026 12:00" follows it.
enum ROEParser {
  static func reading(_ data: Data, queue: String) throws -> Reading {
    let page = try text(of: data)
    guard let table = page.slices(from: "<table", to: "</table>").first(where: { $0.contains("Підчерга") }) else {
      throw ScheduleError.unreadable("no table of sub-queues")
    }
    let rows = table.slices(from: "<tr", to: "</tr>").map(cells)
    guard let queues = rows.first(where: { $0.first == ["Підчерга"] })?.dropFirst().map({ $0.joined() }) else {
      throw ScheduleError.unreadable("no row of sub-queues")
    }
    guard let column = queues.firstIndex(of: queue) else { throw ScheduleError.unknownQueue(queue) }
    let days = try rows.compactMap { row -> ScheduleDay? in
      guard let first = row.first, first.count == 1, let day = KyivDay(dotted: first[0]) else { return nil }
      guard row.count == queues.count + 1 else { throw ScheduleError.unreadable("a row of \(row.count) cells") }
      let lines = row[1 + column]
      if lines == ["Очікується"] { return ScheduleDay(day, .waiting) }
      guard !lines.isEmpty else { throw ScheduleError.unreadable("an empty cell") }
      return ScheduleDay(day, .published, slots: try slots(off: lines.map(interval)))
    }
    return Reading(
      days: days,
      updated: page.slice(from: "Оновлено:", to: "<").flatMap { Kyiv.date(dotted: $0.trimmingCharacters(in: .whitespacesAndNewlines)) }
    )
  }

  /// The text in each cell of a row, by the stretches between its tags.
  private static func cells(_ row: Substring) -> [[String]] {
    row.slices(from: "<td", to: "</td>").map { cell in
      // Each piece is a tag and the text after it: `p style="white-space:nowrap">14:00 - 18:00`.
      cell.split(separator: "<").compactMap { piece in
        let text = piece.drop { $0 != ">" }.dropFirst()
          .replacingOccurrences(of: "&nbsp;", with: " ")
          .trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
      }
    }
  }
}
