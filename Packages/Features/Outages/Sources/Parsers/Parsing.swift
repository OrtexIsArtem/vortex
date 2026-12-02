import Foundation

// What the parsers share: the sources' ways of writing days, times and intervals, and plain scanning of HTML. Anything
// unexpected throws `ScheduleError.unreadable` rather than guess.

extension KyivDay {
  /// "02.12.2026".
  init?(dotted text: some StringProtocol) {
    let parts = text.split(separator: ".")
    guard parts.count == 3, let day = Int(parts[0]), let month = Int(parts[1]), let year = Int(parts[2]) else { return nil }
    self.init(year: year, month: month, day: day)
  }

  /// "2026-12-02", alone or at the start of "2026-12-02T00:00:00+02:00".
  init?(iso text: some StringProtocol) {
    let parts = text.prefix(10).split(separator: "-")
    guard parts.count == 3, let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]) else { return nil }
    self.init(year: year, month: month, day: day)
  }

  /// The moment the day's wall clock reads `minutes` after midnight, under 24 hours.
  func time(_ minutes: Int) -> Date? {
    guard (0..<24 * 60).contains(minutes) else { return nil }
    return Kyiv.calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: start)
  }
}

extension Kyiv {
  /// "02.12.2026 11:14", Kyiv time.
  static func date(dotted text: some StringProtocol) -> Date? {
    let parts = text.split(separator: " ")
    guard parts.count == 2, let day = KyivDay(dotted: parts[0]), let minutes = minutes(parts[1]) else { return nil }
    return day.time(minutes)
  }

  /// The minutes from midnight of "10:30", up to "24:00".
  static func minutes(_ text: some StringProtocol) -> Int? {
    let parts = text.split(separator: ":")
    guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]), (0..<60).contains(minute),
          (0...24 * 60).contains(hour * 60 + minute)
    else { return nil }
    return hour * 60 + minute
  }
}

/// "2026-12-02T09:30:05+00:00" or "2026-12-02T09:23:00.000000Z": a time with its offset. Fractions of a second are
/// dropped.
func isoDate(_ text: String) -> Date? {
  var text = text
  if let dot = text.firstIndex(of: "."), let zone = text[dot...].firstIndex(where: { "Z+-".contains($0) }) {
    text.removeSubrange(dot..<zone)
  }
  return ISO8601DateFormatter().date(from: text)
}

/// The interval of "10:30-14:00" or "14:00 - 18:00" in minutes from midnight. An end of "00:00", "23:59" or "24:00" is
/// the day's end.
func interval(_ text: some StringProtocol) throws -> (start: Int, end: Int) {
  let ends = text.split(whereSeparator: { "-–—".contains($0) })
  guard ends.count == 2, let start = Kyiv.minutes(ends[0].trimmingCharacters(in: .whitespaces)),
        let end = Kyiv.minutes(ends[1].trimmingCharacters(in: .whitespaces))
  else { throw ScheduleError.unreadable("an interval \(text)") }
  return (start, end == 0 || end == 23 * 60 + 59 ? 24 * 60 : end)
}

/// A day's 48 half-hours: off in the intervals given, on in the rest; or, when the source lists the intervals `on` too,
/// on in those and unknown in the rest. Each interval starts and ends on a half-hour.
func slots(off: [(start: Int, end: Int)], on: [(start: Int, end: Int)]? = nil) throws -> [SlotState] {
  var slots = Array(repeating: on == nil ? SlotState.on : .unknown, count: ScheduleDay.slotCount)
  for (intervals, state) in [(on ?? [], SlotState.on), (off, .off)] {
    for (start, end) in intervals {
      guard start % 30 == 0, end % 30 == 0, 0 <= start, start < end, end <= 24 * 60 else {
        throw ScheduleError.unreadable("an interval of \(start)–\(end) min, not whole half-hours of a day")
      }
      for slot in start / 30..<end / 30 { slots[slot] = state }
    }
  }
  return slots
}

/// JSON of the shape `T` describes.
func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
  do {
    return try JSONDecoder().decode(type, from: data)
  } catch {
    throw ScheduleError.unreadable("JSON: \(error)")
  }
}

/// The text of a page.
func text(of data: Data) throws -> String {
  guard let text = String(data: data, encoding: .utf8) else { throw ScheduleError.unreadable("text that isn't UTF-8") }
  return text
}

extension StringProtocol {
  /// The first stretch between `start` and the next `end` after it.
  func slice(from start: String, to end: String) -> SubSequence? {
    guard let open = range(of: start), let close = self[open.upperBound...].range(of: end) else { return nil }
    return self[open.upperBound..<close.lowerBound]
  }

  /// Each stretch between `start` and the next `end` after it, in order.
  func slices(from start: String, to end: String) -> [SubSequence] {
    var slices: [SubSequence] = []
    var rest = self[...]
    while let open = rest.range(of: start), let close = rest[open.upperBound...].range(of: end) {
      slices.append(rest[open.upperBound..<close.lowerBound])
      rest = rest[close.upperBound...]
    }
    return slices
  }
}
