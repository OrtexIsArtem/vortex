import ComposableArchitecture
import CoreGraphics
import Foundation

/// How long ago the person typed or touched anything, and whether they hold a mouse button down: the window server's own
/// counters, read when asked. They say when, never which key or where, so macOS asks for no permission.
@DependencyClient
public struct InputActivityClient: Sendable {
  /// Since a key was last pressed in any app.
  public var sinceLastKey: @Sendable () -> Duration = { .zero }
  /// Since the last input of any kind: a key, a click, a scroll or a move of the pointer.
  public var sinceLastInput: @Sendable () -> Duration = { .zero }
  /// Since the pointer last moved, clicked or scrolled. A finger that only rests on the trackpad is input, but none of these.
  public var sinceLastPointing: @Sendable () -> Duration = { .zero }
  /// A mouse button is down, as while something is dragged.
  public var isMouseButtonDown: @Sendable () -> Bool = { false }
}

extension InputActivityClient: DependencyKey {
  public static let liveValue = InputActivityClient(
    sinceLastKey: { since(.keyDown) },
    // `kCGAnyInputEventType`, a macro Swift doesn't import.
    sinceLastInput: { since(CGEventType(rawValue: ~0)!) },
    sinceLastPointing: { pointing.map(since).min() ?? .zero },
    isMouseButtonDown: { [.left, .right, .center].contains { CGEventSource.buttonState(.combinedSessionState, button: $0) } }
  )

  private static let pointing: [CGEventType] = [
    .mouseMoved, .scrollWheel, .leftMouseUp, .rightMouseUp, .otherMouseUp, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged,
  ]

  public static let testValue = InputActivityClient()

  private static func since(_ type: CGEventType) -> Duration {
    let awake = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: type)
    return .seconds(LastSleep.current.timeSince(awake: awake, now: Date().timeIntervalSince1970))
  }
}

/// When the Mac last slept, in seconds since 1970; zeros if it hasn't since it started. The window server's counters
/// stand still meanwhile, so what came before is that much longer ago than they say.
struct LastSleep {
  var began: TimeInterval
  var ended: TimeInterval

  static var current: Self { Self(began: time("kern.sleeptime"), ended: time("kern.waketime")) }

  /// How long ago something was that happened so many waking seconds ago. By a clock set back to before the Mac woke
  /// nobody can say whether that was before the sleep.
  func timeSince(awake: TimeInterval, now: TimeInterval) -> TimeInterval {
    now >= ended && awake > now - ended ? awake + ended - began : awake
  }

  private static func time(_ name: String) -> TimeInterval {
    var time = timeval()
    var size = MemoryLayout<timeval>.size
    sysctlbyname(name, &time, &size, nil, 0)
    return TimeInterval(time.tv_sec) + TimeInterval(time.tv_usec) / 1_000_000
  }
}

extension DependencyValues {
  public var inputActivityClient: InputActivityClient {
    get { self[InputActivityClient.self] }
    set { self[InputActivityClient.self] = newValue }
  }
}
