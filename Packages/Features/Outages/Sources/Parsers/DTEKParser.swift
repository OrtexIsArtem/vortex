import Foundation

/// DTEK's format, which the mirrors outage-data-ua and OE_OUTAGE_DATA copy: each day under the Unix time of its Kyiv
/// midnight, each queue under "GPV" and its name ("GPV5.1") as hours "1"…"24", each a word for the hour or one half of
/// it. outage-data-ua adds the operator's notice (`attention`), which may say emergency outages are on.
enum DTEKParser {
  /// `maybeAllHour`: an m-word makes the whole hour maybe, as in OE_OUTAGE_DATA's files, whose collector writes another
  /// operator's "off, then switching" hour as "msecond": its other half is never read as on.
  static func reading(_ data: Data, queue: String, maybeAllHour: Bool) throws -> Reading {
    let file = try decode(File.self, from: data)
    let days = try file.fact.data.map { midnight, queues in
      guard let seconds = TimeInterval(midnight) else { throw ScheduleError.unreadable("a day \(midnight)") }
      guard let hours = queues["GPV" + queue] else { throw ScheduleError.unknownQueue(queue) }
      return ScheduleDay(
        KyivDay(Date(timeIntervalSince1970: seconds)), .published, slots: try slots(hours, maybeAllHour: maybeAllHour)
      )
    }
    let attention = file.attention?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    return Reading(
      days: days.sorted { $0.day < $1.day },
      updated: file.fact.update.flatMap(Kyiv.date(dotted:)),
      notice: attention.isEmpty ? nil : Notice(text: attention, isEmergency: saysEmergencyOutages(attention))
    )
  }

  /// Whether the operator's own words say emergency outages are on: a clause of them names екстрені or аварійні
  /// відключення, ГАВ or СГАВ in the part it starts with, and doesn't call them off. Kyiv oblast's notice of 2 December
  /// does, for two of its raions; "діють стабілізаційні відключення", stabilisation outages alone, doesn't.
  private static func saysEmergencyOutages(_ text: String) -> Bool {
    clauses(text.lowercased()).contains { clause in
      // The parts after the first add only the words that call them off: "тривають аварійно-відновлювальні роботи"
      // after a comma names no outages.
      let first = clause[0]
      let names = namesGAV(first) || (first.contains("відключ") && (first.contains("екстрен") || first.contains("аварійн")))
      return names && !clause.contains { part in callingOff.contains { part.contains($0) } }
    }
  }

  /// The sentences split at commas into clauses, each a part that names outages, ГАВ or the schedules, with the parts
  /// after it that name none: "Аварійні відключення, запроваджені зранку, скасовано" is one clause, which calls them off;
  /// "Застосовано екстрені відключення, графіки не діють" is two, the second calling off only the schedules.
  private static func clauses(_ text: String) -> [[Substring]] {
    text.split(whereSeparator: { ".;!?\n".contains($0) }).flatMap { sentence in
      sentence.split(separator: ",").reduce(into: [[Substring]]()) { clauses, part in
        if clauses.isEmpty || startsClause(part) {
          clauses.append([part])
        } else {
          clauses[clauses.count - 1].append(part)
        }
      }
    }
  }

  /// A part that names outages, ГАВ or СГАВ, or the schedules, "графіки" or "черговість", starts a clause of its own.
  private static func startsClause(_ part: Substring) -> Bool {
    ["відключ", "графік", "черговіст"].contains { part.contains($0) } || namesGAV(part)
  }

  /// ГАВ or СГАВ, as a word.
  private static func namesGAV(_ text: some StringProtocol) -> Bool {
    text.split { !$0.isLetter }.contains { $0 == "гав" || $0 == "сгав" }
  }

  /// What calls emergency outages off in the clause that names them: "скасовано", "скасування", "відмінено",
  /// "завершено", "припинено", "знято", "не застосовуються", "не діють", "більше не", "замість екстрених".
  private static let callingOff = [
    "скасов", "скасув", "відмін", "завершен", "припинен", "знят", "не застосов", "не діют", "не діє", "більше не",
    "замість екстрен", "замість аварійн",
  ]

  private struct File: Decodable {
    let fact: Fact
    let attention: Attention?
  }

  private struct Fact: Decodable {
    /// Day → queue key → hour → word.
    let data: [String: [String: [String: String]]]
    /// "02.12.2026 11:14", Kyiv time.
    let update: String?
  }

  private struct Attention: Decodable {
    let text: String?
  }

  /// DTEK's words for an hour, as its own legend explains them: "first" is off for the first 30 minutes, "mfirst"
  /// maybe off for them.
  private static let halves: [String: [SlotState]] = [
    "yes": [.on, .on],
    "no": [.off, .off],
    "first": [.off, .on],
    "second": [.on, .off],
    "maybe": [.maybe, .maybe],
    "mfirst": [.maybe, .on],
    "msecond": [.on, .maybe],
  ]

  private static func slots(_ hours: [String: String], maybeAllHour: Bool) throws -> [SlotState] {
    guard hours.count == 24 else { throw ScheduleError.unreadable("\(hours.count) hours") }
    return try (1...24).flatMap { hour in
      guard let word = hours[String(hour)], let halves = halves[word] else {
        throw ScheduleError.unreadable("hour \(hour): \(hours[String(hour)] ?? "missing")")
      }
      return maybeAllHour && halves.contains(.maybe) ? [.maybe, .maybe] : halves
    }
  }
}
