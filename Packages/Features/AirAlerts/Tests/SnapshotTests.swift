import Foundation
import Testing

@testable import FeatureAirAlerts

/// The two decoders fill one model from each source's answer.
struct SnapshotTests {
  @Test
  func sirenFixtureDecodesEveryActiveAlert() throws {
    let data = try Fixture.data("siren-alerts-1.json")
    // Every alert in the answer, by region and type; a hromada's entry repeats its raion's.
    let entries = try #require(try JSONSerialization.jsonObject(with: data) as? [[String: Any]])
    let listed = Set(entries.flatMap { ($0["activeAlerts"] as? [[String: Any]]) ?? [] }.map {
      "\($0["regionId"] ?? "") \($0["type"] ?? "")"
    })
    let snapshot = try Snapshot(siren: data)
    #expect(Set(snapshot.alerts.map { "\($0.region) \(String(describing: $0.kind).sirenType)" }) == listed)
    // The repeats are one alert: 45 listed, 43 distinct.
    #expect(snapshot.alerts.count == 43)
    let poltava = try #require(snapshot.alerts.first { $0.region == "109" })
    #expect(poltava.kind == .air && poltava.level == .yellow)
    #expect(abs(poltava.since.timeIntervalSince(Fixture.date("2026-12-02T10:15:22Z")) - 0.18248) < 0.001)
    #expect(snapshot.alerts.contains(Alert(region: "9999", kind: .air, level: .red, since: Fixture.date("2022-12-10T22:22:00Z"))))
    #expect(Set(snapshot.alerts.filter { $0.region == "1313" }.map(\.kind)) == [.artillery, .urbanFights])
  }

  @Test
  func anUnexpectedAnswerIsAnErrorNotAGuess() {
    #expect(throws: (any Error).self) { try Snapshot(siren: Fixture.siren([("109", "AIR_SOMETHING", ["Red"], "2026-12-02T10:15:00Z")])) }
    #expect(throws: (any Error).self) { try Snapshot(siren: Fixture.siren([("109", "AIR", ["Red"], "yesterday")])) }
    #expect(throws: (any Error).self) { try Snapshot(siren: Fixture.siren([("", "AIR", ["Red"], "2026-12-02T10:15:00Z")])) }
    #expect(throws: (any Error).self) { try Snapshot(siren: Data("{\"alerts\": []}".utf8)) }
    #expect(throws: (any Error).self) { try Snapshot(alertsInUA: Data("[]".utf8)) }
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
