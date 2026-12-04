import Foundation
import Testing

@testable import FeatureAirAlerts

/// Spec B's news, never by duration, as `News` weighs it: answers' alerts fed straight in, live and at 10:20 UTC on
/// 2 December 2026 unless said, with no clock and no network. A start when a region over the place newly carries an air
/// alert or the level over it rises from yellow to red, from live or late data; the all clear once the last fresh one
/// over it ends, or one of a day that its status shows, leaving it calm, from live data only. A day passing and a new
/// start time are no news.
struct NewsTests {
  static let now = Fixture.date("2026-12-02T10:20:00Z")

  /// A yellow alert comes over Poltava's hromada, then the level rises to red: on the same alert, or as a red alert on
  /// the oblast. Red means "to the shelter at once" (resolution No. 1092), so each is a start, and the alarm turns red.
  @Test(arguments: [false, true])
  func aRiseFromYellowToRedIsAStart(onTheOblast: Bool) {
    let yellow = air("109", .yellow, "2026-12-02T10:16:05Z")
    let red = air(onTheOblast ? "19" : "109", .red, "2026-12-02T10:16:30Z")
    var news = News()
    #expect(news.read([], over: "1060") == nil)
    #expect(news.read([yellow], over: "1060") == .start([yellow], alarms: true))
    #expect(news.alarmLevel == .yellow)
    #expect(news.read(onTheOblast ? [yellow, red] : [red], over: "1060") == .start([red], alarms: true))
    #expect(news.alarmLevel == .red)
  }

  /// Lypetska hromada (1284) has stood under an air alert of its own since March, as in the capture of 2 December; then
  /// its raion, 124, declares a new red one: a region over the hromada newly carries an alert, which is a start.
  @Test
  func aNewAlertOverAStandingOneIsAStart() {
    let standing = air("1284", .red, "2026-03-10T14:01:38Z")
    let raion = air("124", .red, "2026-12-02T10:16:10Z")
    var news = News()
    #expect(news.read([standing], over: "1284") == nil)
    #expect(news.read([standing, raion], over: "1284") == .start([raion], alarms: true))
    #expect(news.alarmLevel == .red)
  }

  /// A red alert of a day or more, which the status ranks below yellow, stands on the hromada itself, as over Lypetska
  /// (1284), or on its oblast, as Luhansk's over Svatove (813), both in the capture of 2 December. The raion declares a
  /// yellow alert, then red: each is a start, the rise at red.
  @Test(arguments: [("1284", "1284", "124"), ("813", "16", "85")])
  func aRiseUnderALongRunningRedIsAStart(place: RegionID, standingOn region: RegionID, raion: RegionID) {
    let standing = air(region, .red, "2026-11-02T02:06:27Z")
    let yellow = air(raion, .yellow, "2026-12-02T10:16:05Z")
    let red = air(raion, .red, "2026-12-02T10:16:30Z")
    var news = News()
    #expect(news.read([standing], over: place) == nil)
    #expect(news.read([standing, yellow], over: place) == .start([yellow], alarms: true))
    #expect(news.alarmLevel == .yellow)
    #expect(news.read([standing, red], over: place) == .start([red], alarms: true))
    #expect(news.alarmLevel == .red)
  }

  /// A red alert stands on Poltava oblast; then Poltava raion declares a yellow one. The start alarms at the level the
  /// hromada's status shows, red, not the yellow that arrived.
  @Test
  func aStartAlarmsAtTheLevelTheStatusShows() {
    let oblast = air("19", .red, "2026-12-02T10:10:00Z")
    let raion = air("109", .yellow, "2026-12-02T10:16:05Z")
    var news = News()
    #expect(news.read([oblast], over: "1060") == nil)
    #expect(news.read([oblast, raion], over: "1060") == .start([raion], alarms: true))
    #expect(news.alarmLevel == .red)
  }

  /// siren.pp.ua lags, its answers late: calm, then a red alert over the hromada, then the same, then calm. Late data
  /// may start an alert, once, but never ends one: the next live answer does. No data tells nothing.
  @Test
  func lateDataStartsAnAlertButNeverEndsIt() {
    let red = air("109", .red, "2026-12-02T10:16:00Z")
    var news = News()
    #expect(news.read([red], over: "1060", .noData) == nil)
    #expect(news.seen == nil)
    #expect(news.read([], over: "1060", .delayed) == nil)
    #expect(news.read([red], over: "1060", .delayed) == .start([red], alarms: true))
    #expect(news.read([red], over: "1060", .delayed) == nil)
    #expect(news.read([], over: "1060", .delayed) == nil)
    #expect(news.seen == [red] && news.alarmLevel == .red)
    #expect(news.read([], over: "1060", .noData) == nil)
    #expect(news.read([], over: "1060") == .end)
    #expect(news.alarmLevel == nil)
  }

  /// Late data never ends an alert of a day either: Crimea's, missing from a late answer, stays seen; the next live
  /// answer without it is the all clear.
  @Test
  func lateDataNeverEndsADaysAlert() {
    let crimea = air("9999", .red, "2022-12-10T22:22:00Z")
    var news = News()
    #expect(news.read([crimea], over: "9999") == nil)
    #expect(news.read([], over: "9999", .delayed) == nil)
    #expect(news.seen == [crimea])
    #expect(news.read([], over: "9999") == .end)
  }

  /// A red alert over Poltava raion, 23 h 59 min 30 s old at 10:16, goes on past a day: nothing ends.
  @Test
  func anAlertTurningADayOldIsNoNews() {
    let day = air("109", .red, "2026-12-01T10:16:30Z")
    var news = News()
    #expect(news.read([day], over: "1060", at: Fixture.date("2026-12-02T10:16:00Z")) == nil)
    #expect(news.read([day], over: "1060", at: Fixture.date("2026-12-02T10:16:40Z")) == nil)
  }

  /// A yellow alert over Poltava raion starts 23 h 59 min 50 s after it was declared, so the notch alarms; it turns a
  /// day old, then ends. No fresh alert is left once it turns a day old: the alarm ends then, as a day passing is no
  /// news. The hromada's status still shows the alert of a day, so its end is the all clear.
  @Test
  func anAlarmEndsOnceNoFreshAlertIsLeft() {
    let day = air("109", .yellow, "2026-12-01T10:16:21Z")
    var news = News()
    #expect(news.read([], over: "1060", at: Fixture.date("2026-12-02T10:16:00Z")) == nil)
    #expect(news.read([day], over: "1060", at: Fixture.date("2026-12-02T10:16:11Z")) == .start([day], alarms: true))
    #expect(news.alarmLevel == .yellow)
    #expect(news.read([day], over: "1060", at: Fixture.date("2026-12-02T10:16:22Z")) == nil)
    #expect(news.alarmLevel == nil)
    #expect(news.read([], over: "1060", at: Fixture.date("2026-12-02T10:16:33Z")) == .end)
  }

  /// siren.pp.ua bumps the start of Luhansk oblast's alert of a month, so it reads fresh, then it reads a month old
  /// again: it never stopped covering Svatove's hromada, so neither is news.
  @Test
  func aBumpedStartIsNoNews() {
    let month = air("16", .red, "2026-11-02T02:06:27Z")
    let bumped = air("16", .red, "2026-12-02T10:16:05Z")
    var news = News()
    #expect(news.read([month], over: "813") == nil)
    #expect(news.read([bumped], over: "813") == nil)
    #expect(news.read([month], over: "813") == nil)
    #expect(news.alarmLevel == nil)
  }

  /// siren.pp.ua writes an alert of two levels in either of two shapes: two alerts, a level each, or one holding both,
  /// which reads red since its red level. Luhansk oblast, 16, under its own red since November, has a yellow level
  /// declared now, in one shape, then the other, then the first again: none is news, as an alert at its level or higher
  /// on its region holds the yellow on, though the red is a day old.
  @Test
  func anAlertsShapeIsNoNews() {
    let red = air("16", .red, "2026-11-01T22:11:31Z")
    let yellow = air("16", .yellow, "2026-12-02T10:15:30Z")
    var news = News()
    #expect(news.read([red, yellow], over: "16") == nil)
    #expect(news.read([red], over: "16") == nil)
    #expect(news.read([red, yellow], over: "16") == nil)
  }

  /// Kyiv oblast, 14, chosen: we don't know which part of it the person is in, so a part counts. A start when a raion
  /// goes on alert, when another does, and when the alert grows to all of it; none for a raion more while all of it is
  /// under alert, nor while parts clear; one all clear, once none is left.
  @Test
  func anOblastStartsWithAPartAndClearsOnlyOnceAllOfItIsCalm() {
    func yellow(_ regions: [RegionID]) -> Set<Alert> {
      Set(regions.map { air($0, .yellow, "2026-12-02T10:16:05Z") })
    }
    var news = News()
    #expect(news.read([], over: "14") == nil)
    #expect(news.read(yellow(["75"]), over: "14") == .start(yellow(["75"]), alarms: true))
    #expect(news.read(yellow(["75", "74"]), over: "14") == .start(yellow(["74"]), alarms: true))
    #expect(news.read(yellow(["75", "74", "14"]), over: "14") == .start(yellow(["14"]), alarms: true))
    #expect(news.read(yellow(["75", "74", "14", "73"]), over: "14") == nil)
    #expect(news.read(yellow(["75", "74"]), over: "14") == nil)
    #expect(news.read(yellow(["74"]), over: "14") == nil)
    #expect(news.read([], over: "14") == .end)
  }

  /// Poltava oblast, 19: three of its four raions go on alert at once, one start; the fourth makes it all of the oblast,
  /// a start of its own, though the three's start times move with it.
  @Test
  func partsStartingAtOnceAreOneStart() {
    let three = Set(["106", "107", "108"].map { air($0, .red, "2026-12-02T10:16:05Z") })
    let fourth = air("109", .red, "2026-12-02T10:16:30Z")
    let four = Set(["106", "107", "108"].map { air($0, .red, "2026-12-02T10:16:30Z") }).union([fourth])
    var news = News()
    #expect(news.read([], over: "19") == nil)
    #expect(news.read(three, over: "19") == .start(three, alarms: true))
    #expect(news.read(four, over: "19") == .start([fourth], alarms: true))
  }

  /// Dnipropetrovsk oblast, 9: Kryvyi Rih raion, 46, goes red and Dniprovskyi, 44, yellow at once; then Synelnykivskyi,
  /// 48, yellow while Kryvyi Rih stays red. Each start holds what started; the alarm stays at the oblast's level, red.
  @Test
  func aPartStartAlarmsAtThePlacesLevel() {
    let red = air("46", .red, "2026-12-02T10:16:05Z")
    let yellow = air("44", .yellow, "2026-12-02T10:16:05Z")
    let more = air("48", .yellow, "2026-12-02T10:16:20Z")
    var news = News()
    #expect(news.read([], over: "9") == nil)
    #expect(news.read([red, yellow], over: "9") == .start([red, yellow], alarms: true))
    #expect(news.read([red, yellow, more], over: "9") == .start([more], alarms: true))
    #expect(news.alarmLevel == .red)
  }

  /// Poltava raion, 109: Poltava's hromada, inside it, is a part, and a start; the oblast's alert over it makes it all of
  /// the raion, another.
  @Test
  func aRaionStartsWithAHromadaInsideIt() {
    let hromada = air("1060", .red, "2026-12-02T10:16:05Z")
    let oblast = air("19", .red, "2026-12-02T10:16:30Z")
    var news = News()
    #expect(news.read([], over: "109") == nil)
    #expect(news.read([hromada], over: "109") == .start([hromada], alarms: true))
    #expect(news.read([hromada, oblast], over: "109") == .start([oblast], alarms: true))
  }

  /// Alerts of a day or more never start: one on a hromada of Dnipropetrovsk oblast, 9, newly seen, is no start. Under
  /// Luhansk oblast's alert of a month, 16, a fresh one on Svatove raion, 85, is a start in a part of it, and its end the
  /// all clear: the alert of a month is background.
  @Test
  func aDaysAlertInsideIsNoNewsAndAFreshOneUnderADaysIs() {
    let month = air("16", .red, "2026-11-02T02:06:27Z")
    var dnipropetrovsk = News()
    #expect(dnipropetrovsk.read([month], over: "9") == nil)
    #expect(dnipropetrovsk.read([month, air("353", .yellow, "2026-09-17T12:19:54Z")], over: "9") == nil)

    let svatove = air("85", .yellow, "2026-12-02T10:16:05Z")
    var luhansk = News()
    #expect(luhansk.read([month], over: "16") == nil)
    #expect(luhansk.read([month, svatove], over: "16") == .start([svatove], alarms: true))
    #expect(luhansk.read([month], over: "16") == .end)
    #expect(luhansk.alarmLevel == nil)
  }

  /// Pokrovska (353) and Chervonohryhorivka (356), two hromadas of Nikopol raion, 47, in Dnipropetrovsk oblast, 9, have
  /// stood under air alerts of their own since September, as in every capture: background. A fresh alert on a part,
  /// Kryvyi Rih raion, 46, or Nikopol's hromada, 351, is a start; its end is the all clear, and the alarm ends.
  @Test(arguments: [("9", "46"), ("47", "351")])
  func aDaysAlertOnAPartIsBackground(place: RegionID, part: RegionID) {
    let days: Set<Alert> = [air("353", .yellow, "2026-09-17T10:06:09Z"), air("356", .yellow, "2026-09-17T10:06:55Z")]
    let fresh = air(part, .yellow, "2026-12-02T10:16:05Z")
    var news = News()
    #expect(news.read(days, over: place) == nil)
    #expect(news.read(days.union([fresh]), over: place) == .start([fresh], alarms: true))
    #expect(news.alarmLevel == .yellow)
    #expect(news.read(days, over: place) == .end)
    #expect(news.alarmLevel == nil)
  }

  /// Pokrovska's hromada, 353, under its own alert since September: Nikopol raion's fresh alert over it is a start, and
  /// its end the all clear, as the alert of a day is background.
  @Test
  func aHromadaUnderItsOwnDaysAlertHearsAFreshOne() {
    let own = air("353", .yellow, "2026-09-17T10:06:09Z")
    let raion = air("47", .yellow, "2026-12-02T10:16:05Z")
    var news = News()
    #expect(news.read([own], over: "353") == nil)
    #expect(news.read([own, raion], over: "353") == .start([raion], alarms: true))
    #expect(news.read([own], over: "353") == .end)
  }

  /// An alert of a day that the place's status shows ends as a fresh one does, with the all clear, though it never
  /// alarmed: over Pokrovska's hromada, 353, its own since September; over Crimea, 9999, its own since 2022; over Luhansk
  /// oblast, 16, its own since November, beside one on Svatove's hromada, 813, which alone leaves the oblast calm, so its
  /// end later is no news; over Verkhovyna raion, 67, those on its three hromadas, which cover it together.
  @Test(arguments: [
    ("353", ["353"], "2026-09-17T10:06:09Z", nil), ("9999", ["9999"], "2022-12-10T22:22:00Z", nil),
    ("16", ["16"], "2026-11-01T22:11:31Z", "813"), ("67", ["620", "621", "622"], "2026-10-01T08:00:00Z", nil),
  ] as [(RegionID, [RegionID], String, RegionID?)])
  func aDaysAlertTheStatusShowsEndsWithTheAllClear(place: RegionID, on regions: [RegionID], since: String, part: RegionID?) {
    let own = Set(regions.map { air($0, .red, since) })
    let background = Set(part.map { [air($0, .yellow, "2026-09-20T08:00:00Z")] } ?? [])
    var news = News()
    #expect(news.read(own.union(background), over: place) == nil)
    #expect(news.read(background, over: place) == .end)
    #expect(news.alarmLevel == nil)
    #expect(news.read([], over: place) == nil)
  }

  /// A gap in the data: Crimea's alert since 2022 is missing from one answer, then back with the same start. Its end
  /// was posted, so it is a start again, as the person would otherwise believe it over: once, without the alarm, which
  /// only a fresh alert raises. Its end, when it goes again, is the all clear again.
  @Test
  func anAlertBackAfterItsAllClearIsAStartAgain() {
    let crimea = air("9999", .red, "2022-12-10T22:22:00Z")
    var news = News()
    #expect(news.read([crimea], over: "9999") == nil)
    #expect(news.read([], over: "9999") == .end)
    #expect(news.read([crimea], over: "9999") == .start([crimea], alarms: false))
    #expect(news.alarmLevel == nil)
    #expect(news.read([crimea], over: "9999") == nil)
    #expect(news.read([], over: "9999") == .end)
  }

  /// Crimea's alert since 2022 ends: the all clear. A fresh yellow one on Crimea starts and alarms; the next answer drops
  /// it and brings the alert of 2022 back: a start, and the alarm ends at once, as no fresh alert is left, rather than
  /// at a next answer that may never come.
  @Test
  func anAlarmEndsAsADaysAlertComesBackInAFreshOnesPlace() {
    let crimea = air("9999", .red, "2022-12-10T22:22:00Z")
    let fresh = air("9999", .yellow, "2026-12-02T10:16:05Z")
    var news = News()
    #expect(news.read([crimea], over: "9999") == nil)
    #expect(news.read([], over: "9999") == .end)
    #expect(news.read([fresh], over: "9999") == .start([fresh], alarms: true))
    #expect(news.alarmLevel == .yellow)
    #expect(news.read([crimea], over: "9999") == .start([crimea], alarms: false))
    #expect(news.alarmLevel == nil)
  }

  /// An alert back is a start only once its own end was posted, and once per end. Pokrovska's hromada, 353, is under its
  /// own alert since September: the all clear posts its end, or that of a red level declared on it, another alert with
  /// another start. Nikopol raion, 47, declares a fresh one, Pokrovska's back with it if it went: one start. Pokrovska's
  /// then drops out while the raion's is on, which holds its end back, and comes back: no news.
  @Test(arguments: [false, true])
  func anAlertBackIsAStartOnlyAfterItsOwnEndWasPosted(redLevel: Bool) {
    let pokrovska = air("353", .yellow, "2026-09-17T10:06:09Z")
    let red = air("353", .red, "2026-12-02T10:15:30Z")
    let raion = air("47", .yellow, "2026-12-02T10:16:20Z")
    var news = News()
    #expect(news.read(redLevel ? [pokrovska, red] : [pokrovska], over: "353") == nil)
    #expect(news.read(redLevel ? [pokrovska] : [], over: "353") == .end)
    #expect(news.read([pokrovska, raion], over: "353") == .start(redLevel ? [raion] : [pokrovska, raion], alarms: true))
    #expect(news.read([raion], over: "353") == nil)
    #expect(news.read([pokrovska, raion], over: "353") == nil)
  }

  /// Luhansk oblast, 16, is under its own alert since November, and Svatove's hromada, 813, inside it, under one of a
  /// day: both end, the all clear. Svatove's comes back as Svatove raion, 85, declares a fresh one: alone on a part, it
  /// is background, so only the raion's starts.
  @Test
  func aPartsDaysAlertBackBesideAFreshOneIsBackground() {
    let oblast = air("16", .red, "2026-11-01T22:11:31Z")
    let svatove = air("813", .yellow, "2026-09-20T08:00:00Z")
    let raion = air("85", .yellow, "2026-12-02T10:16:20Z")
    var news = News()
    #expect(news.read([oblast, svatove], over: "16") == nil)
    #expect(news.read([], over: "16") == .end)
    #expect(news.read([svatove, raion], over: "16") == .start([raion], alarms: true))
  }

  /// The all clear posts the end of a fresh alert, and of one of a day only while the status showed it. Verkhovyna
  /// raion, 67: an alert of a day on its hromada 620, a part alone, so background, and a fresh one on 621 end in one
  /// answer, the fresh one's all clear. 620's comes back, now with alerts of a day on 621 and 622 that make the three
  /// cover the raion, as after a gap in the data: its end was never posted, so it is no start.
  @Test
  func aPartsDaysAlertThatEndedUnshownIsNoStartWhenItComesBack() {
    let day = air("620", .red, "2026-10-01T08:00:00Z")
    let covering: Set<Alert> = [day, air("621", .red, "2026-10-02T08:00:00Z"), air("622", .red, "2026-10-03T08:00:00Z")]
    var news = News()
    #expect(news.read([day, air("621", .yellow, "2026-12-02T10:16:05Z")], over: "67") == nil)
    #expect(news.read([], over: "67") == .end)
    #expect(news.read(covering, over: "67") == nil)
  }

  /// A red level declared on Pokrovska's yellow alert of a day (353), then gone again, as siren.pp.ua dates each level
  /// apart: the red one starts, and once it is gone and nothing fresh is left, it has ended, so the all clear comes and
  /// the alarm ends; for Dnipropetrovsk oblast around it, 9, or the hromada itself.
  @Test(arguments: ["9", "353"])
  func aRedLevelOnADaysYellowEndsWithTheAllClear(place: RegionID) {
    let yellow = air("353", .yellow, "2026-09-17T10:06:09Z")
    let red = air("353", .red, "2026-12-02T10:16:05Z")
    var news = News()
    #expect(news.read([yellow], over: place) == nil)
    #expect(news.read([red], over: place) == .start([red], alarms: true))
    #expect(news.alarmLevel == .red)
    #expect(news.read([yellow], over: place) == .end)
    #expect(news.alarmLevel == nil)
  }
}

/// An air alert on a region, at a level, declared at a time.
private func air(_ region: RegionID, _ level: Alert.Level, _ since: String) -> Alert {
  Alert(region: region, kind: .air, level: level, since: Fixture.date(since))
}

extension News {
  /// What these alerts bring over the place, read from data of that freshness, at `NewsTests.now` unless said.
  fileprivate mutating func read(
    _ alerts: Set<Alert>, over place: RegionID, _ reading: Freshness.Reading = .live, at now: Date = NewsTests.now
  ) -> Change? {
    read(Snapshot(alerts: alerts), reading: reading, place: place, in: Fixture.regions, at: now)
  }
}
