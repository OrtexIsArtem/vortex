import Foundation
import Testing

@testable import FeatureAirAlerts

/// The two decoders fill one model from each source's answer.
struct SnapshotTests {
  @Test(arguments: [("siren-alerts-1.json", 43), ("siren-alerts-2.json", 42)])
  func sirenFixtureDecodesEveryActiveAlert(fixture: String, distinct: Int) throws {
    let data = try Fixture.data(fixture)
    // Every alert in the answer, by region and type; a hromada's entry repeats its raion's, and the repeat is one alert.
    let entries = try #require(try JSONSerialization.jsonObject(with: data) as? [[String: Any]])
    let listed = Set(entries.flatMap { ($0["activeAlerts"] as? [[String: Any]]) ?? [] }.map {
      "\($0["regionId"] ?? "") \($0["type"] ?? "")"
    })
    let snapshot = try Snapshot(siren: data)
    #expect(Set(snapshot.alerts.map { "\($0.region) \(String(describing: $0.kind).sirenType)" }) == listed)
    #expect(snapshot.alerts.count == distinct)
    #expect(snapshot.alerts.contains(Alert(region: "9999", kind: .air, level: .red, since: Fixture.date("2022-12-10T22:22:00Z"))))
  }

  @Test
  func sirenFixturesKeepEachAlertsLevelAndStart() throws {
    let morning = Fixture.siren
    let poltava = try #require(morning.alerts.first { $0.region == "109" })
    #expect(poltava.kind == .air && poltava.level == .yellow)
    #expect(abs(poltava.since.timeIntervalSince(Fixture.date("2026-12-02T10:15:22Z")) - 0.642451) < 0.001)
    #expect(Set(morning.alerts.filter { $0.region == "1313" }.map(\.kind)) == [.artillery, .urbanFights])

    // 46 minutes later Poltava raion's alert ran on, though its lastUpdate had moved, and the oblast's other raions were
    // under one too.
    let later = try Snapshot(siren: Fixture.data("siren-alerts-2.json"))
    let raions = later.alerts.filter { ["106", "107", "108", "109"].contains($0.region) }
    #expect(raions.count == 4 && raions.allSatisfy { $0.kind == .air && $0.level == .yellow })
    let status = later.status(of: "1060", in: Fixture.regions, reading: .live, at: Fixture.date("2026-12-02T11:02:00Z"))
    #expect(status.air == .alert(.yellow))
    #expect(status.since.map { abs($0.timeIntervalSince(Fixture.date("2026-12-02T10:15:22Z"))) < 1 } == true)
  }

  /// An alert starts when its level was declared, the level's `createdAt`: siren.pp.ua moves an alert's `lastUpdate` on
  /// while it runs, hours on in these entries of both captures, 35 minutes on for Poltava raion's (109) in the second.
  /// Without a `createdAt`, its `lastUpdate`.
  @Test(arguments: ["siren-alerts-1.json", "siren-alerts-2.json"])
  func anAlertStartsWhenItsLevelWasDeclared(fixture: String) throws {
    let snapshot = try Snapshot(siren: Fixture.data(fixture))
    let declared = [
      "16": "2026-11-01T22:11:31.582527Z", "48": "2026-12-01T20:53:54.55818Z", "353": "2026-09-17T10:06:09.751296Z",
      "356": "2026-09-17T10:06:55.083779Z", "109": "2026-12-02T10:15:22.642451Z",
    ]
    for (region, createdAt) in declared {
      let alert = try #require(snapshot.alerts.first { $0.region == region && $0.kind == .air })
      let start = try Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(createdAt)
      #expect(abs(alert.since.timeIntervalSince(start)) < 0.001, "\(region)")
    }

    let noCreatedAt = Data(#"[{"activeAlerts": [{"regionId": "109", "type": "AIR", "lastUpdate": "2026-12-02T10:15:00Z", "activeAlertLevels": [{"alertLevel": "Yellow"}]}]}]"#.utf8)
    #expect(try Snapshot(siren: noCreatedAt).alerts.map(\.since) == [Fixture.date("2026-12-02T10:15:00Z")])
    let noLevel = try Snapshot(siren: Fixture.siren([("109", "AIR", nil, "2026-12-02T10:15:00Z")]))
    #expect(noLevel.alerts.map(\.since) == [Fixture.date("2026-12-02T10:15:00Z")])
  }

  @Test
  func aMalformedAnswerIsAnErrorNotAGuess() {
    // A malformed field, a missing one, a wrong shape.
    #expect(throws: (any Error).self) { try Snapshot(siren: Fixture.siren([("109", "AIR", ["Red"], "yesterday")])) }
    #expect(throws: (any Error).self) { try Snapshot(siren: Fixture.siren([("", "AIR", ["Red"], "2026-12-02T10:15:00Z")])) }
    #expect(throws: (any Error).self) {
      try Snapshot(siren: Data(#"[{"activeAlerts": [{"regionId": "109", "lastUpdate": "2026-12-02T10:15:00Z"}]}]"#.utf8))
    }
    #expect(throws: (any Error).self) {
      try Snapshot(siren: Data(#"[{"activeAlerts": [{"regionId": 109, "type": "AIR", "lastUpdate": "2026-12-02T10:15:00Z"}]}]"#.utf8))
    }
    #expect(throws: (any Error).self) { try Snapshot(siren: Data(#"{"alerts": []}"#.utf8)) }
    #expect(throws: (any Error).self) { try Snapshot(alertsInUA: Data("[]".utf8)) }
    #expect(throws: (any Error).self) {
      try Snapshot(alertsInUA: Data(#"{"alerts": [{"location_uid": "109", "alert_type": "air_raid"}]}"#.utf8))
    }
  }

  @Test
  func unknownAlertTypeShowsAsOtherAndNeverFillsTheMap() throws {
    let since = "2026-12-02T10:15:00Z"
    let siren = try Snapshot(siren: Fixture.siren([("109", "BALLOONS", ["Yellow"], since), ("140", "UNKNOWN", nil, since)]))
    let alertsInUA = try Snapshot(alertsInUA: Data(#"""
      {"alerts": [{"location_uid": "109", "alert_type": "balloons", "alert_level": "yellow", "started_at": "\#(since)"}]}
      """#.utf8))
    #expect(siren.alerts.allSatisfy { $0.kind == .unknown } && siren.alerts.count == 2)
    #expect(alertsInUA.alerts.map(\.kind) == [.unknown])

    for snapshot in [siren, alertsInUA] {
      // A badge on Poltava's hromada and an item in the list, as the other kinds are: never a fill, never yellow.
      let poltava = snapshot.status(of: "1060", in: Fixture.regions, reading: .live, at: Fixture.now)
      #expect(poltava == PlaceStatus(air: .calm, since: nil, others: [.unknown]))
      #expect(snapshot.list(at: Fixture.now).contains { $0.region == "109" && $0.kind == .unknown })
      #expect(snapshot.alerts.allSatisfy { $0.airLevel(at: Fixture.now) == nil })
      let areas = Fixture.map.areas(snapshot, tree: Fixture.regions, reading: .live, at: Fixture.now)
      #expect(areas.values.allSatisfy { $0 == .calm })
    }
  }

  /// Decision 12's live check: siren.pp.ua and alerts.in.ua, captured in the same second, 23:14:27 UTC on 2 December
  /// 2026, put the same areas under an air alert, at the same levels. Crimea is 29 at alerts.in.ua, which the decoder
  /// maps to the official 9999. alerts.in.ua also lists cities of its own, with ids the official tree doesn't know, each
  /// beside its hromada's alert: 5564, the city of Zaporizhzhia (564), the known difference; and 5351, the city of
  /// Nikopol (351). Read against the tree, they are left out (`known(in:)`).
  @Test
  func bothSourcesInOneSecondPutTheSameAreasUnderAnAirAlert() throws {
    let siren = try Snapshot(siren: Fixture.data("siren-20261202T231427Z.json"))
    let alertsInUA = try Snapshot(alertsInUA: Fixture.data("alertsinua-20261202T231427Z.json"))
    func air(_ snapshot: Snapshot) -> [RegionID: Alert.Level] {
      Dictionary(snapshot.alerts.filter { $0.kind == .air }.map { ($0.region, $0.level) }) { first, _ in first }
    }
    let cities: [RegionID: RegionID] = ["5564": "564", "5351": "351"]
    #expect(air(siren).count == 23)
    #expect(air(alertsInUA).filter { cities[$0.key] == nil } == air(siren))
    for (city, hromada) in cities {
      #expect(Fixture.regions.regions[city] == nil)
      #expect(air(alertsInUA)[city] == air(siren)[hromada])
    }
    #expect(air(alertsInUA.known(in: Fixture.regions)) == air(siren))
  }

  @Test
  func alertsInUAFixtureMapsCrimeaAndCityIds() throws {
    let snapshot = try Snapshot(alertsInUA: Fixture.data("alerts-in-ua-active.json"))
    let regions = Set(snapshot.alerts.map(\.region))
    // Crimea's 29 and Sevastopol's 30 are the official tree's Crimea; the cities keep their ids, which are the official
    // ones, though alerts.in.ua calls them hromadas.
    #expect(regions == ["16", "9999", "109", "1293", "564", "351", "1313", "122"])
    #expect(snapshot.alerts.contains(Alert(region: "9999", kind: .air, level: .red, since: Fixture.date("2022-12-10T22:22:00Z"))))
    #expect(snapshot.alerts.contains(Alert(region: "109", kind: .air, level: .yellow, since: Fixture.date("2026-12-02T10:15:12Z"))))
    #expect(snapshot.alerts.contains(Alert(region: "1313", kind: .artillery, level: .red, since: Fixture.date("2024-05-20T09:31:37Z"))))
    // No level is red.
    #expect(snapshot.alerts.first { $0.region == "122" }?.level == .red)

    // The official tree places them: Kharkiv's own alert, and Poltava's hromada under its raion's.
    let kharkiv = snapshot.status(of: "1293", in: Fixture.regions, reading: .live, at: Fixture.now)
    #expect(kharkiv.air == .alert(.red))
    let poltava = snapshot.status(of: "1060", in: Fixture.regions, reading: .live, at: Fixture.now)
    #expect(poltava.air == .alert(.yellow))
  }
}

extension String {
  /// siren.pp.ua's name for a kind, as `Alert.Kind` prints it.
  fileprivate var sirenType: String {
    ["air": "AIR", "artillery": "ARTILLERY", "urbanFights": "URBAN_FIGHTS", "chemical": "CHEMICAL", "nuclear": "NUCLEAR", "unknown": "UNKNOWN"][self] ?? self
  }
}
