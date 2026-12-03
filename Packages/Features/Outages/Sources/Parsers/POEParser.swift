import Foundation

/// Poltavaoblenergo's two pages.
/// - `dynamicgpv-info.php`: a block per published day, with its date in words ("2 грудня 2026 року"), a table of the
///   twelve sub-queues by half-hour (on, off, or the switching half-hour, "Електроенергії може не бути"), and
///   "Оновлено: 1 грудня 2026 19:21". An empty page is the site's own "no schedule today".
/// - `dynamic-unloading-info.php`: the regimes in force. Today's emergency outages (ГАВ, СГАВ) are the notice.
enum POEParser {
  static func reading(page: Data, regimes: Data, queue: String, now: Date) throws -> Reading {
    let page = try text(of: page)
    // The regimes give only the notice: without them, or unreadable, there's none.
    let notice = try? self.notice(regimes, today: KyivDay(now))
    guard !page.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      return Reading(days: [ScheduleDay(KyivDay(now), .unknown)], notice: notice)
    }
    let blocks = page.components(separatedBy: #"<div class="gpvinfodetail">"#).dropFirst()
    guard !blocks.isEmpty else { throw ScheduleError.unreadable("no day") }
    var days: [ScheduleDay] = []
    var updated: Date?
    for block in blocks {
      // The date is the first bold text before the table that is one.
      let header = block.components(separatedBy: "<table").first ?? block
      guard let day = header.slices(from: "<b>", to: "</b>").lazy.compactMap({ kyivDay(words: $0.split(separator: " ")) }).first
      else { throw ScheduleError.unreadable("a day without its date") }
      if let table = block.slice(from: #"<table class="gpv-table">"#, to: "</table>") {
        days.append(ScheduleDay(day, .published, slots: try slots(table, queue: queue)))
      } else {
        days.append(ScheduleDay(day, .unknown))
      }
      if let stamp = block.slice(from: "Оновлено:", to: "<").flatMap(stamp) {
        updated = max(updated ?? stamp, stamp)
      }
    }
    return Reading(days: days, updated: updated, notice: notice)
  }

  /// The queue's row: its 48 cells, each by the state its class names.
  private static func slots(_ table: Substring, queue: String) throws -> [SlotState] {
    for row in table.slices(from: "<tr", to: "</tr>") {
      guard let label = row.slice(from: #"<td class="gpv-q""#, to: "</td>")?.split(separator: ">").last,
            label.trimmingCharacters(in: .whitespaces) == queue
      else { continue }
      return try row.slices(from: #"<td class=""#, to: #"""#).dropFirst().map { cell in
        let classes = cell.split(separator: " ")
        guard classes.contains("gpv-c") else { throw ScheduleError.unreadable("a cell \(cell)") }
        if classes.contains("gpv-s1") { return .on }
        if classes.contains("gpv-s2") { return .off }
        if classes.contains("gpv-s3") { return .maybe }
        throw ScheduleError.unreadable("a cell \(cell)")
      }
    }
    throw ScheduleError.unknownQueue(queue)
  }

  private static let months = [
    "січня", "лютого", "березня", "квітня", "травня", "червня",
    "липня", "серпня", "вересня", "жовтня", "листопада", "грудня",
  ]

  /// The day of "2 грудня 2026 року".
  private static func kyivDay(words: [Substring]) -> KyivDay? {
    guard words.count >= 3, let number = Int(words[0]), let month = months.firstIndex(of: String(words[1])),
          let year = Int(words[2])
    else { return nil }
    return KyivDay(year: year, month: month + 1, day: number)
  }

  /// "1 грудня 2026 19:21".
  private static func stamp(_ text: Substring) -> Date? {
    let words = text.split(separator: " ")
    guard words.count == 4, let day = kyivDay(words: words), let minutes = Kyiv.minutes(words[3]) else { return nil }
    return day.time(minutes)
  }

  private struct Regime: Decodable {
    /// "02-12-2026".
    let unloaddata: String
    let unloadingtypeid: Int
    /// "ГАВ".
    let unloadingtypename: String
    /// "з 00:00 по 23:59".
    let note: String?
  }

  /// Today's emergency outages as the site words them, each its type and its note, "ГАВ з 00:00 по 23:59": its codes 1
  /// (ГАВ) and 2 (СГАВ).
  private static func notice(_ data: Data, today: KyivDay) throws -> Notice? {
    let lines = try decode([Regime].self, from: data)
      .filter { [1, 2].contains($0.unloadingtypeid) && KyivDay(dotted: $0.unloaddata.replacing("-", with: ".")) == today }
      .map { "\($0.unloadingtypename) \($0.note ?? "")".trimmingCharacters(in: .whitespaces) }
    return lines.isEmpty ? nil : Notice(text: lines.joined(separator: "\n"), isEmergency: true)
  }
}
