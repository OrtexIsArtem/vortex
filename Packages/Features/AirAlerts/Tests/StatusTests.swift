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
}
