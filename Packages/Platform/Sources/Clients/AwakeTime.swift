import ComposableArchitecture

extension DependencyValues {
  /// How long the Mac has been awake, from a start of its own: under a closed lid it stands still. A test gives its own
  /// clock's.
  public var awakeTime: @Sendable () -> Duration {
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
