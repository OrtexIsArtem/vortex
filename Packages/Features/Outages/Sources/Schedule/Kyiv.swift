import Foundation

/// Kyiv wall-clock time, in which every schedule is written: a day is 48 half-hours from midnight, and the clocks skip
/// an hour in spring and repeat one in autumn.
enum Kyiv {
  // Every macOS Vortex runs on knows the zone by this name.
  static let timeZone = TimeZone(identifier: "Europe/Kyiv")!

  static let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    return calendar
  }()

  /// The half-hour of its Kyiv day that `date` falls in, 0..<48, read off the wall clock: no date falls in the hour the
  /// clocks skip, and both passes of the hour they repeat fall in the same two.
  static func slot(of date: Date) -> Int {
    let time = calendar.dateComponents([.hour, .minute], from: date)
    return (time.hour ?? 0) * 2 + (time.minute ?? 0) / 30
  }

  /// The real half-hours of `day` in order, each with the slot it reads: 48 on most days, 46 when the clocks go forward,
  /// 50 when they go back. Kyiv's clocks change by a whole hour, so every real half-hour starts on a wall-clock one.
  static func halfHours(of day: KyivDay) -> [(start: Date, slot: Int)] {
    var halfHours: [(start: Date, slot: Int)] = []
    var start = day.start
    let end = day.next.start
    while start < end {
      halfHours.append((start, slot(of: start)))
      start += halfHour
    }
    return halfHours
  }

  static let halfHour: TimeInterval = 30 * 60
}

/// A calendar day in Kyiv, as schedules name their days.
struct KyivDay: Hashable, Comparable, Sendable {
  let year: Int
  let month: Int
  let day: Int

  /// The day `date` falls on in Kyiv.
  init(_ date: Date) {
    let parts = Kyiv.calendar.dateComponents([.year, .month, .day], from: date)
    year = parts.year ?? 0
    month = parts.month ?? 0
    day = parts.day ?? 0
  }

  /// Nil for a day that doesn't exist, such as 31.02.2026.
  init?(year: Int, month: Int, day: Int) {
    guard let date = Kyiv.calendar.date(from: DateComponents(year: year, month: month, day: day)) else { return nil }
    self.init(date)
    guard self.year == year, self.month == month, self.day == day else { return nil }
  }

  /// Midnight, which Kyiv's clocks never skip.
  var start: Date {
    Kyiv.calendar.date(from: DateComponents(year: year, month: month, day: day))!
  }

  var next: KyivDay {
    KyivDay(Kyiv.calendar.date(byAdding: .day, value: 1, to: start)!)
  }

  /// The day as `style` names it, "Wednesday, 2 December", read on Kyiv's calendar whatever zone the style holds: a Mac
  /// west of Kyiv would name the day before, as SwiftUI's `Text(_:format:)` puts the Mac's zone in the style.
  func formatted(_ style: Date.FormatStyle) -> String {
    var style = style
    style.timeZone = Kyiv.timeZone
    return start.formatted(style)
  }

  static func < (lhs: KyivDay, rhs: KyivDay) -> Bool {
    (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
  }
}

extension Date {
  /// "14:30" on Kyiv's wall clock, in 24 hours as the schedules write it; as the end of a period, midnight is "24:00".
  func kyivClock(asEnd: Bool = false) -> String {
    let time = Kyiv.calendar.dateComponents([.hour, .minute], from: self)
    let (hour, minute) = (time.hour ?? 0, time.minute ?? 0)
    return String(format: "%02ld:%02ld", asEnd && hour == 0 && minute == 0 ? 24 : hour, minute)
  }

  /// The hours since midnight on Kyiv's wall clock: 15.5 at 15:30.
  var kyivHours: Double {
    let time = Kyiv.calendar.dateComponents([.hour, .minute, .second], from: self)
    return Double(time.hour ?? 0) + Double(time.minute ?? 0) / 60 + Double(time.second ?? 0) / 3600
  }

  /// Whether a Mac in `zone` reads the same time as Kyiv's clocks at this moment, as Bucharest's does.
  func readsKyivTime(in zone: TimeZone) -> Bool {
    zone.secondsFromGMT(for: self) == Kyiv.timeZone.secondsFromGMT(for: self)
  }
}
