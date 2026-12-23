import ComposableArchitecture
import Foundation

/// When something happens, on both of the feature's clocks.
struct Moment: Sendable {
  /// The wall's, which says "done at 14:05".
  var date: Date
  /// One that stands still while the Mac sleeps, which says how long a chat works or waits: under a closed lid it does
  /// neither.
  var awake: Duration
}

extension DependencyValues {
  /// How long the Mac has been awake, from a start of its own. A test gives its own clock's.
  var awakeTime: @Sendable () -> Duration {
    get { self[AwakeTimeKey.self] }
    set { self[AwakeTimeKey.self] = newValue }
  }
}

private enum AwakeTimeKey: DependencyKey {
  static let liveValue: @Sendable () -> Duration = {
    let start = SuspendingClock.now
    return { start.duration(to: .now) }
  }()

  static let testValue: @Sendable () -> Duration = unimplemented("awakeTime", placeholder: .zero)
}
