import Foundation

/// One of the account's two limits: what the person set for it, its last number, and until when the notch is silent about
/// it. It has no clock: whoever asks says what time it is.
struct Limit: Codable, Equatable, Sendable {
  static let thresholds = Array(stride(from: 50, through: 95, by: 5))

  /// The notch tells of it.
  var isOn = true
  /// From how much on, in percent: one of `thresholds`.
  var threshold: Int { didSet { if let percent, percent < threshold { toldUntil = nil } } }
  private(set) var percent: Int?
  /// When it starts over; nil: Claude Code didn't say.
  private(set) var resetsAt: Date?
  private(set) var readAt: Date?
  /// The notch has told that it passed its threshold, and is silent about that until then.
  private(set) var toldUntil: Date?

  init(threshold: Int) {
    self.threshold = threshold
  }

  /// The newest number wins, whichever chat it came from. `last` is what that chat told before: after every turn it tells
  /// its last answer's number again, and another chat may have told a newer one since.
  mutating func read(_ reading: Measure.Limit, after last: Measure.Limit? = nil, at now: Date) {
    guard reading != last || (percent, resetsAt) == (reading.percent, reading.resetsAt) else { return }
    (percent, resetsAt, readAt) = (reading.percent, reading.resetsAt, now)
    guard let told = toldUntil else { return }
    let end = reading.resetsAt ?? .distantFuture
    // One and the same reset may be told a second later or earlier, or not at all. Another one is another account's, or
    // that of five hours he has reset himself: the silence still lasts until the one he was told of.
    let isSame = max(end, told) == .distantFuture ? now < told : abs(end.timeIntervalSince(told)) < 60
    if isSame { toldUntil = reading.percent < threshold ? nil : end }
  }

  /// The person knows now: silent until its reset, or until it is under the threshold.
  mutating func tell(at now: Date) {
    if isPassed(at: now) { toldUntil = resetsAt ?? .distantFuture }
  }

  /// Nil once its reset has passed: nobody has said yet how much of the new one is used.
  func known(at now: Date) -> Int? {
    now < resetsAt ?? .distantFuture ? percent : nil
  }

  func isPassed(at now: Date) -> Bool {
    isOn && known(at: now).map { $0 >= threshold } ?? false
  }

  func isTold(at now: Date) -> Bool {
    toldUntil.map { now < $0 } ?? false
  }
}

/// Which of the two it is.
enum LimitWindow: String, CaseIterable, Sendable {
  case fiveHour, week
}

extension AgentsSettings {
  subscript(window: LimitWindow) -> Limit {
    get {
      switch window {
      case .fiveHour: fiveHour
      case .week: week
      }
    }
    set {
      switch window {
      case .fiveHour: fiveHour = newValue
      case .week: week = newValue
      }
    }
  }
}
