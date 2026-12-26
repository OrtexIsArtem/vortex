import ComposableArchitecture
import Foundation
import VortexCore

/// The account's two limits at the notch: at the bottom of every card, a line as one passes its threshold or is used up,
/// and a marker while Claude works. All of it follows from the last numbers, from what the notch has told, and from the
/// time.
extension AgentsFeature.State {
  /// The line of a limit that has passed its threshold, and the one of a limit that is used up.
  static let limitLine = "limit"
  static let usedUpLine = "limit-out"

  /// From this age on a number has its time beside it.
  private static let oldAge: TimeInterval = 10 * 60
  /// How long the markers outlive the last work.
  private static let markersStay: TimeInterval = 5 * 60

  // MARK: What has changed

  /// The account's numbers, whichever chat they came from; `last` is what that one told before. A limit that an answer
  /// doesn't tell of keeps its last one.
  mutating func read(_ measure: Measure, after last: Measure, at now: Date) {
    $settings.withLock {
      if let fiveHour = measure.fiveHour { $0.fiveHour.read(fiveHour, after: last.fiveHour, at: now) }
      if let week = measure.week { $0.week.read(week, after: last.week, at: now) }
    }
  }

  /// The person knows of every limit that is over its threshold now.
  mutating func tellLimits(at now: Date) {
    $settings.withLock { settings in
      for window in LimitWindow.allCases { settings[window].tell(at: now) }
    }
  }

  /// Notes who works and which limit is used up. Once that is back, the chats it stopped are no news any more.
  mutating func followLimits(at now: Date) {
    // An old terminal never tells that Esc has stopped a turn, and who waits for the person stands still.
    let isWorking = chats.contains { $0.chat.hasMod && $0.worksSince != nil && $0.wait == nil }
    restsSince = isWorking ? nil : restsSince ?? now
    let last = usedUp
    usedUp = LimitWindow.allCases.filter { settings[$0].known(at: now) == 100 }
      .max { (settings[$0].resetsAt ?? .distantFuture) < (settings[$1].resetsAt ?? .distantFuture) }
    if usedUp != last {
      usedUpTold = nil
      if usedUp == nil { forgetStopped() }
    }
    // Once told of it he hears of it again only from a chat he has written in since.
    if usedUp != nil, let usedUpTold {
      for chat in stopped where (chat.wroteAt ?? .distantPast) < usedUpTold { chats[id: chat.id]?.failure?.stage = .over }
    }
  }

  /// The chats that stopped on a used-up limit, as long as nobody has been told.
  var stopped: IdentifiedArrayOf<ChatState> {
    chats.filter { $0.failure?.failure == .limit && $0.failure?.stage == .line }
  }

  mutating func forgetStopped() {
    for id in stopped.ids { chats[id: id]?.failure?.stage = .over }
  }

  // MARK: What stands at the notch

  /// The card with both limits at its bottom, and how full its chat is. Nothing of it until a limit was ever read.
  func withLimits(_ card: NotchCard, context: Int? = nil, showsResets: Bool = false, at now: Date) -> NotchCard {
    let limits = LimitWindow.allCases.map { (window: $0, limit: settings[$0]) }
    guard limits.contains(where: { $0.limit.readAt != nil }) else { return card }
    var card = card
    card.meters = limits.map { window, limit in
      NotchCard.Meter(
        id: window.rawValue, title: window.title, value: limit.known(at: now).map { Double($0) / 100 },
        note: showsResets ? limit.reset(at: now) : nil
      )
    }
    if let context {
      let title = String(localized: "Context", bundle: .module)
      card.meters.append(NotchCard.Meter(id: "context", title: title, value: Double(context) / 100))
    }
    let oldest = limits.filter { $0.limit.known(at: now) != nil }.compactMap(\.limit.readAt).min()
    if let oldest, now >= oldest + Self.oldAge {
      card.metersNote = String(localized: "as of \(oldest.text(at: now))", bundle: .module)
    }
    return card
  }

  /// One line for a used-up limit, however many chats have stopped on it. A limit that isn't among the two is an error
  /// like any other.
  func usedUpLine(at now: Date) -> NotchLine? {
    guard let chat = stopped.first else { return nil }
    var line = NotchLine(id: Self.usedUpLine, title: Failure.limit.title, staysFor: .seconds(10), priority: 2)
    if stopped.count == 1 {
      line.text = chat.chat.title
      line.app = app(showing: chat)
    }
    if let usedUp {
      line.title = usedUp.reached
      line.text = settings[usedUp].reset(at: now)
    }
    return line
  }

  /// A limit has passed its threshold; of two the one with more used.
  func limitLine(at now: Date) -> NotchLine? {
    passed(isTold: false, at: now).max { $0.percent < $1.percent }.map { window, percent in
      NotchLine(
        id: Self.limitLine, title: window.used(percent), text: settings[window].reset(at: now), staysFor: .seconds(6)
      )
    }
  }

  /// `5h 72%` left of the notch and `w 91%` right of it, each once its line has been, while Claude works and a while
  /// after.
  func markers(at now: Date) -> NotchIndicator? {
    let told = passed(isTold: true, at: now)
    guard now < (restsSince ?? .distantFuture) + Self.markersStay,
      let larger = told.max(by: { $0.percent < $1.percent })
    else { return nil }
    func marker(of window: LimitWindow) -> [NotchIndicator.Item] {
      told.filter { $0.window == window }.map { .text(window.marker($0.percent)) }
    }
    return NotchIndicator(
      leading: marker(of: .fiveHour), trailing: marker(of: .week), inOneEar: marker(of: larger.window), priority: .gauge
    )
  }

  private func passed(isTold: Bool, at now: Date) -> [(window: LimitWindow, percent: Int)] {
    LimitWindow.allCases.compactMap { window in
      let limit = settings[window]
      guard limit.isPassed(at: now), limit.isTold(at: now) == isTold, let percent = limit.percent else { return nil }
      return (window, percent)
    }
  }

  /// When any of it changes next although nothing happens: a limit starts over, a number gets old, the markers have stood
  /// for long enough, or the chats' card is out, which says how long each has waited or worked.
  func nextChange(after now: Date) -> Date? {
    guard isRunning else { return nil }
    let known = LimitWindow.allCases.map { settings[$0] }.filter { $0.known(at: now) != nil }
    let moments = known.map(\.resetsAt) + known.map { $0.readAt?.addingTimeInterval(Self.oldAge) }
      + [markers(at: now) == nil ? nil : restsSince?.addingTimeInterval(Self.markersStay)]
      + [called == .chats ? now.addingTimeInterval(60) : nil]
    return moments.compactMap { $0 }.filter { $0 > now }.min()
  }
}

extension LimitWindow {
  /// On a card.
  fileprivate var title: String {
    switch self {
    case .fiveHour: String(localized: "5 hours", bundle: .module)
    case .week: String(localized: "Week", bundle: .module)
    }
  }

  fileprivate func used(_ percent: Int) -> String {
    switch self {
    case .fiveHour: String(localized: "\(percent)% of the 5-hour limit used", bundle: .module)
    case .week: String(localized: "\(percent)% of the weekly limit used", bundle: .module)
    }
  }

  fileprivate var reached: String {
    switch self {
    case .fiveHour: String(localized: "5-hour limit reached", bundle: .module)
    case .week: String(localized: "Weekly limit reached", bundle: .module)
    }
  }

  /// In the ear, the same in every language.
  fileprivate func marker(_ percent: Int) -> String {
    switch self {
    case .fiveHour: "5h \(percent)%"
    case .week: "w \(percent)%"
    }
  }
}

extension Limit {
  /// "Resets at 16:27", on another day with its date; nil as long as nobody has said when.
  fileprivate func reset(at now: Date) -> String? {
    guard known(at: now) != nil, let resetsAt else { return nil }
    let time = resetsAt.text(at: now)
    return resetsAt.isSameDay(as: now)
      ? String(localized: "Resets at \(time)", bundle: .module) : String(localized: "Resets \(time)", bundle: .module)
  }
}

extension Date {
  fileprivate func isSameDay(as other: Date) -> Bool { Calendar.current.isDate(self, inSameDayAs: other) }

  /// The time of the day, on another day than `now` with its date: "16:27", "24 December at 10:00".
  fileprivate func text(at now: Date) -> String {
    let time = Date.FormatStyle(date: .omitted, time: .shortened)
    return formatted(isSameDay(as: now) ? time : time.day().month(.wide))
  }
}
