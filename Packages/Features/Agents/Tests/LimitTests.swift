import Foundation
import Testing

@testable import FeatureAgents

/// When one of the account's limits is news, and for how long the notch is silent about it after that. What time it is
/// comes from the test, always.
struct LimitTests {
  /// The five hours end here, and the next ones five hours later.
  static let reset = Date(timeIntervalSince1970: 1_766_500_069)
  static let nextReset = reset + 5 * 3600

  var limit = Limit(threshold: 70)

  /// So many minutes before the reset.
  func before(_ minutes: Double) -> Date { Self.reset - minutes * 60 }

  @Test
  mutating func itsOwnThreshold() {
    #expect(limit.known(at: before(60)) == nil && !limit.isPassed(at: before(60)))
    limit.read(.init(percent: 69, resetsAt: Self.reset), at: before(60))
    #expect(limit.known(at: before(60)) == 69 && !limit.isPassed(at: before(60)))
    limit.read(.init(percent: 70, resetsAt: Self.reset), at: before(50))
    #expect(limit.isPassed(at: before(50)) && !limit.isTold(at: before(50)))
    limit.isOn = false
    #expect(limit.known(at: before(50)) == 70 && !limit.isPassed(at: before(50)))

    let settings = AgentsSettings()
    #expect(settings[.fiveHour] == Limit(threshold: 70) && settings[.week] == Limit(threshold: 90))
    #expect(settings[.fiveHour].isOn && settings[.week].isOn)
    #expect(Limit.thresholds == [50, 55, 60, 65, 70, 75, 80, 85, 90, 95])
  }

  @Test
  mutating func toldOnceAPeriod() {
    limit.read(.init(percent: 72, resetsAt: Self.reset), at: before(60))
    limit.tell(at: before(60))
    #expect(limit.isPassed(at: before(60)) && limit.isTold(at: before(60)))
    for (percent, minutes) in [(73, 50.0), (73, 50), (70, 40), (90, 1)] {
      limit.read(.init(percent: percent, resetsAt: Self.reset), at: before(minutes))
      #expect(limit.isPassed(at: before(minutes)) && limit.isTold(at: before(minutes)))
    }
    let later = Self.reset + 600
    #expect(!limit.isTold(at: later) && !limit.isPassed(at: later))
    limit.read(.init(percent: 71, resetsAt: Self.nextReset), at: later)
    #expect(limit.isPassed(at: later) && !limit.isTold(at: later))
  }

  /// Unless it is the one that stands: then nobody has told a newer one, and it is as good as new.
  @Test
  mutating func whatAChatTellsAgainIsNoNews() {
    let older = Measure.Limit(percent: 69, resetsAt: Self.reset)
    let newer = Measure.Limit(percent: 70, resetsAt: Self.reset)
    limit.read(older, at: before(60))
    limit.read(newer, at: before(50))
    limit.tell(at: before(50))
    limit.read(older, after: older, at: before(40))
    #expect(limit.percent == 70 && limit.readAt == before(50) && limit.isTold(at: before(40)))
    limit.read(newer, after: newer, at: before(30))
    #expect(limit.percent == 70 && limit.readAt == before(30) && limit.isTold(at: before(30)))
    // Told by a chat for the first time, a lower one counts, as after a reset by hand.
    limit.read(older, after: newer, at: before(20))
    #expect(limit.percent == 69 && limit.readAt == before(20) && !limit.isTold(at: before(20)))
  }

  /// Claude Code says it a second later or earlier from one answer to the next.
  @Test
  mutating func aJitteringResetIsTheSamePeriod() {
    let end = Self.reset + 0.5
    limit.read(.init(percent: 72, resetsAt: Self.reset), at: before(60))
    limit.tell(at: before(60))
    limit.read(.init(percent: 73, resetsAt: Self.reset + 1), at: before(8))
    #expect(limit.known(at: end) == 73 && limit.isTold(at: end))
    // Also when that answer comes in this very second.
    limit.read(.init(percent: 73, resetsAt: Self.reset), at: before(7))
    #expect(limit.known(at: end) == nil && !limit.isPassed(at: end))
    limit.read(.init(percent: 74, resetsAt: Self.reset + 1), at: end)
    #expect(limit.isPassed(at: end) && limit.isTold(at: end))
    #expect(limit.known(at: Self.reset + 1) == nil && !limit.isTold(at: Self.reset + 1))
  }

  /// Two accounts on one Mac take turns: the numbers are those of the one that spoke last, and what he was told of the
  /// first holds until its reset. Only then the other one's word comes.
  @Test
  mutating func anotherAccountChangesNothingOfWhatHeWasTold() {
    let others = Self.reset + 2 * 3600
    limit.read(.init(percent: 72, resetsAt: Self.reset), at: before(60))
    limit.tell(at: before(60))
    for (minutes, percent, end) in [(50.0, 40, others), (40, 73, Self.reset), (30, 41, others), (20, 74, Self.reset), (10, 80, others)] {
      limit.read(.init(percent: percent, resetsAt: end), at: before(minutes))
      #expect(limit.known(at: before(minutes)) == percent && limit.isTold(at: before(minutes)))
    }
    #expect(limit.isPassed(at: Self.reset) && !limit.isTold(at: Self.reset))
    limit.tell(at: Self.reset)
    // Also if the one he hasn't been told of ends first.
    limit.read(.init(percent: 5, resetsAt: Self.reset + 3600), at: Self.reset)
    #expect(limit.isTold(at: others - 1) && !limit.isTold(at: others))
  }

  /// He resets the five hours himself: they begin anew, with a reset of their own. The silence lasts no longer for that.
  @Test
  mutating func fiveHoursResetByHandAreSilentUntilTheOldOnesEnd() {
    let anew = before(120) + 5 * 3600
    limit.read(.init(percent: 72, resetsAt: Self.reset), at: before(150))
    limit.tell(at: before(150))
    limit.read(.init(percent: 2, resetsAt: anew), at: before(120))
    limit.read(.init(percent: 71, resetsAt: anew), at: before(10))
    #expect(limit.isPassed(at: before(10)) && limit.isTold(at: before(10)))
    #expect(limit.isPassed(at: Self.reset) && !limit.isTold(at: Self.reset))
  }

  /// He resets the week himself, and its reset time stays the same.
  @Test
  mutating func underTheThresholdItIsArmedAgain() {
    limit = Limit(threshold: 90)
    limit.read(.init(percent: 91, resetsAt: Self.reset), at: before(600))
    limit.tell(at: before(600))
    limit.read(.init(percent: 3, resetsAt: Self.reset), at: before(500))
    #expect(!limit.isPassed(at: before(500)) && !limit.isTold(at: before(500)))
    limit.read(.init(percent: 92, resetsAt: Self.reset), at: before(60))
    #expect(limit.isPassed(at: before(60)) && !limit.isTold(at: before(60)))
  }

  @Test
  mutating func anotherThresholdArmsIt() {
    limit.read(.init(percent: 72, resetsAt: Self.reset), at: before(60))
    limit.tell(at: before(60))
    // As high as the last number or lower, it is still what he was told of.
    limit.threshold = 60
    #expect(limit.isTold(at: before(60)))
    limit.threshold = 80
    #expect(!limit.isPassed(at: before(60)) && !limit.isTold(at: before(60)))
    limit.read(.init(percent: 81, resetsAt: Self.reset), at: before(30))
    #expect(limit.isPassed(at: before(30)) && !limit.isTold(at: before(30)))
  }

  /// Not 0 either: nobody has said so.
  @Test
  mutating func pastItsResetItIsUnknown() {
    limit.read(.init(percent: 95, resetsAt: Self.reset), at: before(60))
    #expect(limit.known(at: before(0.01)) == 95)
    #expect(limit.known(at: Self.reset) == nil && !limit.isPassed(at: Self.reset))
    // What comes too late says nothing of the new five hours, and there is nothing to tell of it.
    limit.read(.init(percent: 96, resetsAt: Self.reset), at: Self.reset + 5)
    limit.tell(at: Self.reset + 5)
    #expect(limit.known(at: Self.reset + 5) == nil && limit.toldUntil == nil)
  }

  /// Then only the number says when it is over.
  @Test
  mutating func withoutAResetItIsSilentUntilItIsUnderTheThreshold() {
    limit.read(.init(percent: 72, resetsAt: nil), at: before(60))
    limit.tell(at: before(60))
    #expect(limit.known(at: Self.nextReset) == 72 && limit.isTold(at: Self.nextReset))
    limit.read(.init(percent: 80, resetsAt: Self.nextReset), at: Self.reset)
    #expect(limit.isTold(at: Self.reset) && !limit.isTold(at: Self.nextReset))
    limit.read(.init(percent: 10, resetsAt: nil), at: Self.nextReset)
    #expect(limit.known(at: Self.nextReset) == 10 && !limit.isTold(at: Self.nextReset))
  }

  /// As long as nobody says that it is another one, it is the one he was told of.
  @Test(arguments: [(nil, LimitTests.reset), (LimitTests.reset, nil)] as [(Date?, Date?)])
  mutating func anAnswerMayLeaveTheResetOut(first: Date?, second: Date?) {
    for (percent, isTold) in [(73, true), (10, false)] {
      limit.read(.init(percent: 72, resetsAt: first), at: before(60))
      limit.tell(at: before(60))
      limit.read(.init(percent: percent, resetsAt: second), at: before(50))
      #expect(limit.isTold(at: before(50)) == isTold)
    }
    // Once that one is over it is the next.
    limit.read(.init(percent: 72, resetsAt: Self.reset), at: before(40))
    limit.tell(at: before(40))
    limit.read(.init(percent: 73, resetsAt: nil), at: Self.reset)
    #expect(limit.isPassed(at: Self.reset) && !limit.isTold(at: Self.reset))
  }

  @Test
  mutating func aRelaunchForgetsNothing() throws {
    var settings = AgentsSettings()
    settings[.fiveHour].threshold = 60
    settings[.week].isOn = false
    settings[.fiveHour].read(.init(percent: 72, resetsAt: Self.reset), at: before(60))
    settings[.fiveHour].tell(at: before(60))
    settings[.week].read(.init(percent: 3, resetsAt: nil), at: before(60))
    let back = try JSONDecoder().decode(AgentsSettings.self, from: JSONEncoder().encode(settings))
    #expect(back == settings && back[.fiveHour].isTold(at: before(1)) && !back[.week].isOn)
  }

  @Test
  func anUnreadableLimitIsTheDefault() throws {
    let file = #"{"fiveHour": {"isOn": false, "threshold": "a lot"}, "week": {"isOn": false, "threshold": 60}, "isConnected": true}"#
    let settings = try JSONDecoder().decode(AgentsSettings.self, from: Data(file.utf8))
    #expect(settings[.fiveHour] == Limit(threshold: 70))
    #expect(settings[.week].threshold == 60 && !settings[.week].isOn && settings.isConnected)
    #expect(try JSONDecoder().decode(AgentsSettings.self, from: Data("{}".utf8)) == AgentsSettings())
  }
}
