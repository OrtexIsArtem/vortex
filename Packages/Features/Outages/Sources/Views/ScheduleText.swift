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

  var label: Text {
    switch self {
    case .on: Text("Power on", bundle: .module)
    case .off: Text("No power", bundle: .module)
    case .maybe: Text("Power may be off", bundle: .module)
    case .unknown: Text("No schedule", bundle: .module)
    }
  }
}

extension Change {
  /// "Power on in 2:02"; at the end of the schedule, "No schedule after 24:00".
  func text(from now: Date) -> Text {
    let left = now.countdown(to: date)
    return switch state {
    case .on: Text("Power on in \(left)", bundle: .module)
    case .off: Text("Power off in \(left)", bundle: .module)
    case .maybe: Text("Power may go off in \(left)", bundle: .module)
    case .unknown: Text("No schedule after \(date.kyivClock(asEnd: true))", bundle: .module)
    }
  }
}

extension Date {
  /// "14:30" on Kyiv's wall clock, in 24 hours as the schedules write it; as the end of a period, midnight is "24:00".
  func kyivClock(asEnd: Bool = false) -> String {
    let time = Kyiv.calendar.dateComponents([.hour, .minute], from: self)
    let (hour, minute) = (time.hour ?? 0, time.minute ?? 0)
    return String(format: "%02ld:%02ld", asEnd && hour == 0 && minute == 0 ? 24 : hour, minute)
  }

  /// "2:02": the hours and minutes left to `date`, rounded up to the minute, so 0:00 shows only once it has come.
  func countdown(to date: Date) -> String {
    let minutes = max(Int((date.timeIntervalSince(self) / 60).rounded(.up)), 0)
    return String(format: "%ld:%02ld", minutes / 60, minutes % 60)
  }
}

extension QueueScheme {
  /// "Queue 5.1", or "Group 7" where the operator has groups.
  func label(_ queue: String) -> Text {
    if case .groups = self {
      Text("Group \(queue)", bundle: .module)
    } else {
      Text("Queue \(queue)", bundle: .module)
    }
  }
}
