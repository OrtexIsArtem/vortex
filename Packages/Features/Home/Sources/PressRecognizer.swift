import CoreGraphics
import Foundation

/// A press outside Home's editor, on a widget's own spot or on the grid where no widget is, told event by event: let go
/// before 0.5 s, it is a click; still down at 0.5 s, a hold, at that moment. A press that moves 6 pt or more before then
/// is neither, and so is one a control under it takes: the control keeps its own click. One press at a time; the next
/// one starts over.
struct PressRecognizer: Equatable, Sendable {
  enum Outcome: Equatable, Sendable {
    case click
    case hold
  }

  /// How long a press is down to be a hold.
  static let holdTime: TimeInterval = 0.5
  /// How far a press may move and still be a click or a hold.
  static let slop: CGFloat = 6

  private enum Phase: Equatable, Sendable {
    case idle
    /// Down at `point` since `time`, neither a click nor a hold yet.
    case down(point: CGPoint, time: Date)
    /// Told, moved too far or a control's: nothing more comes of it.
    case over
  }

  private var phase = Phase.idle

  /// The button went down at `point`: on a spot of the widget's own or of the grid, or on a control, which takes the
  /// press.
  mutating func began(at point: CGPoint, time: Date, isOnControl: Bool = false) {
    phase = isOnControl ? .over : .down(point: point, time: time)
  }

  /// The pointer moved with the button down: 6 pt or more from where it went down before 0.5 s, and the press is
  /// neither. At 0.5 s or later, the hold's moment went by untold, as on a busy main thread: it was a hold.
  mutating func moved(to point: CGPoint, time: Date) -> Outcome? {
    guard case let .down(start, began) = phase else { return nil }
    if time.timeIntervalSince(began) >= Self.holdTime {
      phase = .over
      return .hold
    }
    if hypot(point.x - start.x, point.y - start.y) >= Self.slop { phase = .over }
    return nil
  }

  /// 0.5 s after the button went down: still down and within 6 pt, it is a hold.
  mutating func held() -> Outcome? {
    guard case .down = phase else { return nil }
    phase = .over
    return .hold
  }

  /// The button went up: before 0.5 s a click; at 0.5 s or later the hold it was, if that wasn't told yet. No dead zone
  /// lies between the two.
  mutating func ended(time: Date) -> Outcome? {
    defer { phase = .idle }
    guard case let .down(_, began) = phase else { return nil }
    return time.timeIntervalSince(began) < Self.holdTime ? .click : .hold
  }
}
