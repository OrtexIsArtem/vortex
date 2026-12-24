#if DEBUG
  import ComposableArchitecture
  import Foundation

  /// For tests: a clock that moves only when the test moves it, and tells who sleeps on it, as an effect begins in its own time,
  /// and one that goes to sleep after the clock has moved would sleep too long. TestClock's `advance` waits out
  /// `Task.megaYield` at every sleep it wakes, and an hour of the cards' rules has hundreds: minutes on a busy machine.
  public final class ManualClock: Clock, Sendable {
    public struct Instant: InstantProtocol {
      public var offset: Swift.Duration
      public func advanced(by duration: Swift.Duration) -> Self { Self(offset: offset + duration) }
      public func duration(to other: Self) -> Swift.Duration { other.offset - offset }
      public static func < (lhs: Self, rhs: Self) -> Bool { lhs.offset < rhs.offset }
    }

    private let state = LockIsolated(
      (now: Instant(offset: .zero), sleepers: [UUID: (deadline: Instant, wake: CheckedContinuation<Void, any Error>)]())
    )

    public init() {}

    public var now: Instant { state.value.now }
    public var minimumResolution: Swift.Duration { .zero }
    /// When each sleep under way ends, as time since the clock started, the first one first.
    public var deadlines: [Swift.Duration] { state.value.sleepers.values.map(\.deadline.offset).sorted() }

    public func sleep(until deadline: Instant, tolerance: Swift.Duration?) async throws {
      let id = UUID()
      try await withTaskCancellationHandler {
        try await withCheckedThrowingContinuation { wake in
          let isAsleep = state.withValue { state in
            guard !Task.isCancelled, state.now < deadline else { return false }
            state.sleepers[id] = (deadline, wake)
            return true
          }
          if !isAsleep { wake.resume() }
        }
      } onCancel: {
        state.withValue { $0.sleepers.removeValue(forKey: id) }?.wake.resume(throwing: CancellationError())
      }
      try Task.checkCancellation()
    }

    /// Moves the clock on and wakes every sleep that is due.
    public func move(to offset: Swift.Duration) {
      let due = state.withValue { state in
        state.now = Instant(offset: offset)
        let now = state.now
        let due = state.sleepers.filter { $0.value.deadline <= now }
        for id in due.keys { state.sleepers[id] = nil }
        return due.values.map(\.wake)
      }
      for wake in due { wake.resume() }
    }

    /// As TestClock's: whoever is about to sleep goes to sleep first, most likely, and each wakes at its own time.
    public func advance(by duration: Swift.Duration) async {
      let end = now.offset + duration
      await Task.megaYield()
      while let next = deadlines.first, next <= end {
        move(to: next)
        await Task.megaYield()
      }
      move(to: end)
    }
  }
#endif
