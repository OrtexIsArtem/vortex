import AppKit
import SwiftUI
import VortexCore

extension SlotState {
  /// The schedule's colours, the one exception to the monochrome palette: green on, red off, yellow maybe, and the
  /// palette's grey for unknown.
  var color: Color {
    switch self {
    case .on: Color(nsColor: .systemGreen)
    case .off: Color(nsColor: .systemRed)
    case .maybe: Color(nsColor: .systemYellow)
    case .unknown: VortexColor.track
    }
  }

  /// A half-hour that has passed, on Home, in its colour at this opacity.
  static let passedOpacity = 0.45

  var label: Text {
    switch self {
    case .on: Text("Power on", bundle: .module)
    case .off: Text("No power", bundle: .module)
    case .maybe: Text("Power may be off", bundle: .module)
    case .unknown: Text("No schedule", bundle: .module)
    }
  }
}

extension OutagesFeature.Headline {
  /// The headline in the tab's words, which "Now" and the snail's middle say of today too: "Updating…", "Couldn't
  /// update", "No schedule for today", "Emergency outages instead of the schedule"; a schedule, "Schedule published".
  var text: Text {
    switch self {
    case .schedule: Text("Schedule published", bundle: .module)
    case .emergency: Text("Emergency outages instead of the schedule", bundle: .module)
    case .noSchedule: Text("No schedule for today", bundle: .module)
    case .updating: Text("Updating…", bundle: .module)
    case .couldNotUpdate: Text("Couldn't update", bundle: .module)
    }
  }
}

extension Change {
  /// The tab's headline: "Power on in 0:59"; at the end of the schedule, "No schedule after 24:00". While possible
  /// outages show and the yellow may move it to a time still ahead, that time follows, quieter: "or 1:29".
  func text(from now: Date, showsPossibly: Bool) -> Text {
    let left = now.countdown(to: period.start)
    let text = switch period.state {
    case .on: Text("Power on in \(left)", bundle: .module)
    case .off: Text("Power off in \(left)", bundle: .module)
    // A period is never the yellow, which counts as on.
    case .maybe, .unknown: Text("No schedule after \(period.start.kyivEnd(seenAt: now))", bundle: .module)
    }
    guard showsPossibly, let possibly, possibly > now else { return text }
    let quiet = Text("or \(now.countdown(to: possibly))", bundle: .module)
      .font(.system(size: 15).monospacedDigit())
      .foregroundStyle(VortexColor.tertiaryText)
    return text + Text(verbatim: " ") + quiet
  }
}

extension Period {
  /// Under an on period on Home, the yellow in it yet to end: "possibly from 17:00" at its start, "possibly until
  /// 12:30" at its end, "possibly from 17:00 until 20:00" at both, or else the next, "possible outage 14:00–14:30".
  /// Nil without the yellow.
  func possibleOutageNote(seenAt now: Date) -> Text? {
    switch (lateStart, earlyEnd) {
    case let (from?, until?):
      Text("possibly from \(from.kyivClock()) until \(until.kyivEnd(seenAt: now))", bundle: .module)
    case let (from?, nil):
      Text("possibly from \(from.kyivClock())", bundle: .module)
    case let (nil, until?):
      Text("possibly until \(until.kyivEnd(seenAt: now))", bundle: .module)
    case (nil, nil):
      possibleOutages.first.map { Text("possible outage \($0.start.kyivClock())–\($0.end.kyivEnd(seenAt: now))", bundle: .module) }
    }
  }
}

extension KyivDay {
  /// "Wednesday, 2 December" in `locale`, starting a line: `formatted` reads it on Kyiv's calendar.
  func name(in locale: Locale) -> String {
    formatted(Self.nameStyle.locale(locale))
  }

  private static let nameStyle: Date.FormatStyle = {
    var style = Date.FormatStyle.dateTime.weekday(.wide).day().month(.wide)
    style.capitalizationContext = .beginningOfSentence
    return style
  }()
}

extension Date {
  /// The end of a period on Kyiv's clock, seen at `now`: "17:00", or "04:00 tomorrow" on the next day, the latest a
  /// schedule of today and tomorrow reaches. Midnight ends the day before it: "24:00".
  func kyivEnd(seenAt now: Date) -> String {
    let clock = kyivClock(asEnd: true)
    return KyivDay(self - 1) > KyivDay(now) ? String(localized: "\(clock) tomorrow", bundle: .module) : clock
  }

  /// "2:02": the hours and minutes left to `date`, rounded up to the minute, so 0:00 shows only once it has come.
  func countdown(to date: Date) -> String {
    let minutes = max(Int((date.timeIntervalSince(self) / 60).rounded(.up)), 0)
    return String(format: "%ld:%02ld", minutes / 60, minutes % 60)
  }
}

extension QueueScheme {
  /// "Queue 5.1", or "Group 7" where the operator has groups.
  func name(_ queue: String) -> LocalizedStringResource {
    if case .groups = self {
      LocalizedStringResource("Group \(queue)", bundle: .atURL(Bundle.module.bundleURL))
    } else {
      LocalizedStringResource("Queue \(queue)", bundle: .atURL(Bundle.module.bundleURL))
    }
  }

  /// The name with the number first where Ukrainian says it so in a small space, «5.1 черга»; "Queue 5.1" in English.
  /// Its keys differ from `name`'s, and English reads their default values.
  func shortName(_ queue: String) -> LocalizedStringResource {
    if case .groups = self {
      LocalizedStringResource("Group %@, number first", defaultValue: "Group \(queue)", bundle: .atURL(Bundle.module.bundleURL))
    } else {
      LocalizedStringResource("Queue %@, number first", defaultValue: "Queue \(queue)", bundle: .atURL(Bundle.module.bundleURL))
    }
  }

  /// "Queue 5.2 no longer exists. Choose another.", as the tab and the widget say of a queue that's gone.
  func gone(_ queue: String) -> Text {
    if case .groups = self {
      Text("Group \(queue) no longer exists. Choose another.", bundle: .module)
    } else {
      Text("Queue \(queue) no longer exists. Choose another.", bundle: .module)
    }
  }
}
