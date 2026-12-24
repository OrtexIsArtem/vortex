import Foundation
import Testing

@testable import FeatureAirAlerts

/// Spec B's levels: what an alert fills, and what a hromada is under.
struct StatusTests {
  func status(_ place: RegionID, _ snapshot: Snapshot = Fixture.siren, at now: Date = Fixture.now) -> PlaceStatus {
    snapshot.status(of: place, in: Fixture.regions, reading: .live, at: now)
  }

  @Test
  func hromadaIsUnderAlertWhenItsRaionOrOblastIs() {
    // Poltava's hromada has no alert of its own; its raion, 109, is under a yellow one since 10:15.
    let poltava = status("1060")
    #expect(poltava.air == .alert(.yellow))
    #expect(poltava.since.map { abs($0.timeIntervalSince(Fixture.date("2026-12-02T10:15:22Z"))) < 1 } == true)
    // Svatove's hromada, under Luhansk oblast's alert of a month.
    #expect(status("813").air == .alert(.longRunning))
    // Lviv has none above it.
    #expect(status("845") == PlaceStatus(air: .calm, since: nil, others: []))
    // An alert of its own counts too: Vovchansk's artillery, beside its raion's air alert.
    #expect(status("1313").air == .alert(.red))
    #expect(status("1313").others == [.artillery, .urbanFights])
  }

  /// Poltava oblast, 19, and its raion around Poltava, 109: under alert while an alert is over all of it, its own or
  /// its oblast's, or on each of its raions; partly while only a place inside it is, a raion or a hromada; calm with
  /// none.
  @Test
  func anOblastOrARaionIsUnderAlertOverAllOfItOrAPart() {
    let since = Fixture.date("2026-12-02T10:00:00Z")
    func yellow(_ regions: [RegionID]) -> Snapshot {
      Snapshot(alerts: Set(regions.map { Alert(region: $0, kind: .air, level: .yellow, since: since) }))
    }
    let cases: [(alerts: [RegionID], oblast: AreaState, raion: AreaState)] = [
      (["19"], .alert(.yellow), .alert(.yellow)),
      (["109"], .partial(.yellow), .alert(.yellow)),
      (["1060"], .partial(.yellow), .partial(.yellow)),
      (["106", "107", "108"], .partial(.yellow), .calm),
      (["106", "107", "108", "109"], .alert(.yellow), .alert(.yellow)),
      ([], .calm, .calm),
    ]
    for (regions, oblast, raion) in cases {
      #expect(status("19", yellow(regions)).air == oblast, "\(regions)")
      #expect(status("109", yellow(regions)).air == raion, "\(regions)")
    }
    // A part's alert keeps through late data, as a whole one; no data knows nothing.
    #expect(yellow(["109"]).status(of: "19", in: Fixture.regions, reading: .delayed, at: Fixture.now).air == .partial(.yellow))
    #expect(yellow(["109"]).status(of: "19", in: Fixture.regions, reading: .noData, at: Fixture.now) == .unknown)
  }

  /// An area reads the strongest level over it or inside it, since the earliest at that level: a person may be in any
  /// part. A fresh alert on a part outranks a day's over all of it, which alone reads over all; a hromada under both
  /// reads as today. Kharkiv, which the tree keeps at the top, is a part of Kharkiv raion and oblast.
  @Test
  func anAreaReadsTheStrongestLevelOverItOrInside() {
    let (early, late) = (Fixture.date("2026-12-02T10:00:00Z"), Fixture.date("2026-12-02T10:10:00Z"))
    let oblastYellow = Alert(region: "19", kind: .air, level: .yellow, since: early)
    let raionRed = Alert(region: "109", kind: .air, level: .red, since: late)
    let both = status("19", Snapshot(alerts: [oblastYellow, raionRed]))
    #expect(both.air == .alert(.red) && both.since == late)

    // Luhansk oblast, 16, under its alert of a month; then Svatove raion, 85, under a fresh one too.
    let month = Alert(region: "16", kind: .air, level: .red, since: Fixture.date("2026-11-02T02:06:27Z"))
    let svatove = Alert(region: "85", kind: .air, level: .yellow, since: early)
    #expect(status("16", Snapshot(alerts: [month])).air == .alert(.longRunning))
    #expect(status("16", Snapshot(alerts: [month, svatove])).air == .partial(.yellow))
    #expect(status("813", Snapshot(alerts: [month, svatove])).air == .alert(.yellow))

    let kharkiv = Snapshot(alerts: [Alert(region: "1293", kind: .air, level: .red, since: early)])
    #expect(status("124", kharkiv).air == .partial(.red) && status("22", kharkiv).air == .partial(.red))
    #expect(status("1293", kharkiv).air == .alert(.red) && status("125", kharkiv).air == .calm)
  }

  /// An alert of a day on a part is background, as on Pokrovska (353) and Chervonohryhorivka (356) since September:
  /// Nikopol raion, 47, and Dnipropetrovsk oblast, 9, read calm, and a fresh alert on a part tells the part alone. The
  /// map and the list still show them. One of a day over all of the place reads as today: on the hromada itself, or on
  /// each of the raion's hromadas, as the owner confirmed on 4 December 2026.
  @Test
  func aDaysAlertOnAPartLeavesTheAreaCalm() {
    let september = Fixture.date("2026-09-17T10:06:09Z")
    let days = Snapshot(alerts: Set(["353", "356"].map { Alert(region: $0, kind: .air, level: .yellow, since: september) }))
    #expect(status("47", days) == PlaceStatus(air: .calm, since: nil, others: []))
    #expect(status("9", days).air == .calm && status("353", days).air == .alert(.longRunning))
    let nikopol = Fixture.map.areas(days, tree: Fixture.regions, reading: .live, at: Fixture.now)["UA1208"]
    #expect(nikopol == .partial(.longRunning) && days.list(at: Fixture.now).count == 2)

    let kryvyiRih = Alert(region: "46", kind: .air, level: .red, since: Fixture.date("2026-12-02T10:10:00Z"))
    let fresh = status("9", Snapshot(alerts: days.alerts.union([kryvyiRih])))
    #expect(fresh.air == .partial(.red) && fresh.since == kryvyiRih.since)

    let everyHromada = Snapshot(alerts: Set(Fixture.regions.parts(of: "47").map { Alert(region: $0, kind: .air, level: .yellow, since: september) }))
    #expect(status("47", everyHromada).air == .alert(.longRunning) && status("9", everyHromada).air == .calm)
  }

  /// The capture of 2 December declares oblasts raion by raion: Kharkiv's 7 and Donetsk's 8 read under alert all over;
  /// Poltava's one raion of 4 and Kyiv oblast's one of 7 in part; Luhansk under its alert of a month; Lviv calm. The
  /// other kinds are badges only over all of it: Vovchansk's artillery isn't Kharkiv oblast's.
  @Test
  func theCaptureReadsOblastsRaionByRaion() {
    #expect(status("22").air == .alert(.red) && status("28").air == .alert(.red))
    let poltava = status("19")
    #expect(poltava.air == .partial(.yellow))
    #expect(poltava.since.map { abs($0.timeIntervalSince(Fixture.date("2026-12-02T10:15:22Z"))) < 1 } == true)
    #expect(status("14").air == .partial(.yellow))
    #expect(status("16").air == .alert(.longRunning) && status("27").air == .calm)
    #expect(status("22").others.isEmpty && status("122").others.isEmpty && status("1313").others == [.artillery, .urbanFights])
  }

  @Test
  func bothLevelsOrAnUnknownLevelIsRed() throws {
    let since = "2026-12-02T10:15:00Z"
    let snapshot = try Snapshot(siren: Fixture.siren([
      ("140", "AIR", ["Yellow"], since),
      ("141", "AIR", ["Yellow", "Red"], since),
      ("144", "AIR", [], since),
      ("143", "AIR", nil, since),
      ("142", "AIR", ["Orange"], since),
      ("145", "AIR", ["Yellow", "Orange"], since),
    ]))
    let levels = Dictionary(uniqueKeysWithValues: snapshot.alerts.map { ($0.region, $0.level) })
    #expect(levels == ["140": .yellow, "141": .red, "144": .red, "143": .red, "142": .red, "145": .red])

    // Two air alerts over one hromada, a yellow and a red: red.
    let two = Snapshot(alerts: [
      Alert(region: "109", kind: .air, level: .yellow, since: Fixture.date(since)),
      Alert(region: "19", kind: .air, level: .red, since: Fixture.date(since)),
    ])
    #expect(status("1060", two).air == .alert(.red))
  }

  /// An air alert on a region the tree lacks may be over any place. Another kind, a badge at most, or one on the source's
  /// test region is none such, nor is any alert of the captures.
  @Test
  func anAirAlertOnARegionTheTreeLacksIsTold() {
    func isUnknown(_ region: RegionID, _ kind: Alert.Kind = .air) -> Bool {
      Snapshot(alerts: [Alert(region: region, kind: kind, level: .red, since: Fixture.now)]).hasUnknownRegion(in: Fixture.regions)
    }
    #expect(isUnknown("9109"))
    #expect(!isUnknown("109") && !isUnknown("9109", .artillery) && !isUnknown("0"))
    #expect(!Fixture.siren.hasUnknownRegion(in: Fixture.regions))
  }

  @Test
  func otherAlertTypesNeverFillTheMapNorTurnYellow() {
    let since = Fixture.date("2026-12-02T10:00:00Z")
    let snapshot = Snapshot(alerts: Set(Alert.Kind.allCases.filter { $0 != .air }.map {
      Alert(region: "109", kind: $0, level: .yellow, since: since)
    }))
    let poltava = status("1060", snapshot)
    #expect(poltava.air == .calm)
    #expect(poltava.others == [.artillery, .urbanFights, .chemical, .nuclear, .unknown])
    #expect(snapshot.alerts.allSatisfy { $0.airLevel(at: Fixture.now) == nil })
    let areas = Fixture.map.areas(snapshot, tree: Fixture.regions, reading: .live, at: Fixture.now)
    #expect(areas.values.allSatisfy { $0 == .calm })
  }

  @Test
  func alertOf24HoursIsLongRunningAndNotCounted() {
    let now = Fixture.now
    let day = Alert(region: "109", kind: .air, level: .red, since: now.addingTimeInterval(-24 * 60 * 60))
    let fresh = Alert(region: "124", kind: .air, level: .red, since: now.addingTimeInterval(-23 * 60 * 60))
    let yellow = Alert(region: "85", kind: .air, level: .yellow, since: now.addingTimeInterval(-25 * 60 * 60))
    #expect(day.airLevel(at: now) == .longRunning)
    #expect(yellow.airLevel(at: now) == .longRunning)
    #expect(fresh.airLevel(at: now) == .red)

    let snapshot = Snapshot(alerts: [day, fresh, yellow])
    #expect(snapshot.count(at: now) == 1)
    #expect(snapshot.list(at: now).last?.isLongRunning(at: now) == true)
    #expect(snapshot.list(at: now).first == fresh)
    #expect(status("1060", snapshot).air == .alert(.longRunning))

    // A fresh alert outranks one of a day: Lyptsi's hromada, under its own since March and its raion's since 10:10.
    let lyptsi = status("1284")
    #expect(lyptsi.air == .alert(.red))
    #expect(lyptsi.since.map { abs($0.timeIntervalSince(Fixture.date("2026-12-02T10:10:41Z"))) < 1 } == true)
    // The fixture's 43 alerts but Crimea's, Luhansk oblast's and nine on frontline hromadas, all older than a day.
    #expect(Fixture.siren.count(at: Fixture.now) == 32)
  }

  /// The status's last line, and what it shortens to where room runs short, as on Small under a long name: the level
  /// and how long it has run, with "as last known" while delayed (on Small in the duration's place), then the level
  /// alone. Nothing without an alert; an alert of a day tells no duration.
  @Test
  func theLastLineLosesTheDurationFirstThenTheLevel() {
    let since = Fixture.date("2026-12-02T09:08:00Z")
    let partial = PlaceStatus(air: .partial(.red), since: since, others: [])
    let (level, duration) = (AirLevel.red.name, Duration.since(since, now: Fixture.now).alertText)
    for isShort in [false, true] {
      #expect(partial.details(reading: .live, now: Fixture.now, isShort: isShort) == ["\(level) · \(duration)", level])
    }
    let delayed = partial.details(reading: .delayed, now: Fixture.now)
    #expect(delayed.count == 2 && delayed[0].hasPrefix("\(level) · \(duration) · ") && delayed[1] == level)
    let short = partial.details(reading: .delayed, now: Fixture.now, isShort: true)
    #expect(short.count == 2 && short[0].hasPrefix("\(level) · ") && !short[0].contains(duration) && short[1] == level)

    let day = PlaceStatus(air: .alert(.longRunning), since: since, others: [])
    #expect(day.details(reading: .live, now: Fixture.now) == [AirLevel.longRunning.name])
    #expect(PlaceStatus(air: .calm, since: nil, others: []).details(reading: .live, now: Fixture.now).isEmpty)
    #expect(PlaceStatus.unknown.details(reading: .noData, now: Fixture.now).isEmpty)
  }
}
