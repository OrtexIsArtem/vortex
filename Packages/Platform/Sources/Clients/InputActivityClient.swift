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
  /// The main mouse button is down, as while something is dragged.
  public var isMouseButtonDown: @Sendable () -> Bool = { false }
}

extension InputActivityClient: DependencyKey {
  public static let liveValue = InputActivityClient(
    sinceLastKey: { since(.keyDown) },
    // `kCGAnyInputEventType`, a macro Swift doesn't import.
    sinceLastInput: { since(CGEventType(rawValue: ~0)!) },
    isMouseButtonDown: { CGEventSource.buttonState(.combinedSessionState, button: .left) }
  )

  public static let testValue = InputActivityClient()

  private static func since(_ type: CGEventType) -> Duration {
    .seconds(CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: type))
  }
}

extension DependencyValues {
  public var inputActivityClient: InputActivityClient {
    get { self[InputActivityClient.self] }
    set { self[InputActivityClient.self] = newValue }
  }
}
