import ComposableArchitecture

/// Time that counts only while it runs, as a card's 20 seconds, which stand still under the pointer.
struct Stopwatch: Equatable, Sendable {
  private var counted = Duration.zero
  private var runsSince: Duration?

  init(runsSince time: Duration?) {
    runsSince = time
  }

  func read(at time: Duration) -> Duration {
    counted + (runsSince.map { time - $0 } ?? .zero)
  }

  mutating func stop(at time: Duration) {
    counted = read(at: time)
    runsSince = nil
  }

  mutating func run(at time: Duration) {
    if runsSince == nil { runsSince = time }
  }

  /// When it will have counted so much; nil while it stands still.
  func moment(of count: Duration) -> Duration? {
    runsSince.map { $0 + count - counted }
  }
}

/// A look at the rules. A rule asks whether its time has passed; the first one whose time hasn't yet is when to look
/// again, so no rule needs a timer of its own.
struct Look {
  let time: Duration
  private(set) var next: Duration?

  init(at time: Duration) {
    self.time = time
  }

  /// Whether so much time has passed since a moment; since one that never was, any time has.
  mutating func hasPassed(_ duration: Duration, since start: Duration?) -> Bool {
    guard let start else { return true }
    return hasCome(start + duration)
  }

  /// Whether a stopwatch has counted so much.
  mutating func hasPassed(_ duration: Duration, on watch: Stopwatch) -> Bool {
    if watch.read(at: time) >= duration { return true }
    return watch.moment(of: duration).map { hasCome($0) } ?? false
  }

  private mutating func hasCome(_ moment: Duration) -> Bool {
    if moment <= time { return true }
    next = min(next ?? moment, moment)
    return false
  }
}

extension DependencyValues {
  /// The time the cards' rules count in, from a start of its own. It stands still while the Mac sleeps: a card that was
  /// out as the lid closed has the rest of its time when it opens. A test gives its own clock's.
  var elapsedTime: @Sendable () -> Duration {
    get { self[ElapsedTimeKey.self] }
    set { self[ElapsedTimeKey.self] = newValue }
  }
}

private enum ElapsedTimeKey: DependencyKey {
  static let liveValue: @Sendable () -> Duration = {
    let start = SuspendingClock.now
    return { start.duration(to: .now) }
  }()

  static let testValue: @Sendable () -> Duration = unimplemented("elapsedTime", placeholder: .zero)
}
