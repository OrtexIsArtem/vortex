import Foundation
import SwiftUI
import Testing

@testable import FeatureAirAlerts

/// The bundled map and its crosswalk to the official regions, as MapTools/generate-map.py made them.
struct MapTests {
  @Test
  func everyOfficialRaionMapsToExactlyOneShape() {
    let raions = Fixture.regions.regions.values.filter { $0.kind == .raion }
    #expect(raions.count == 122)
    for raion in raions {
      #expect(Fixture.map.shapes.count { $0.region == raion.id } == 1, "\(raion.name)")
    }
  }

  @Test
  func everyShapeMapsToAnAlertId() throws {
    let map = Fixture.map
    #expect(map.shapes.count == 139)
    for shape in map.shapes {
      let region = try #require(Fixture.regions.regions[shape.region], "\(shape.id)")
      #expect(region.kind != .hromada, "\(shape.id)")
      // An oblast's shapes lie in it: the P-code's oblast stands for the region's oblast.
      let oblast = Fixture.regions.lineage(of: region.id).last
      #expect(map.shapes.filter { $0.id.prefix(4) == shape.id.prefix(4) }.allSatisfy {
        Fixture.regions.lineage(of: $0.region).last == oblast
      }, "\(shape.id)")
    }
    // The shapes the official tree has no raion for take their oblast's alerts.
    #expect(map.shapes.filter { $0.region == "9999" }.map(\.id).sorted() == (2...20).filter { $0.isMultiple(of: 2) }
      .map { "UA01" + String(format: "%02d", $0) } + ["UA8500"])
    #expect(map.shapes.filter { $0.region == "16" }.map(\.id).sorted() == ["UA4402", "UA4404", "UA4406", "UA4408"])
    #expect(map.shapes.first { $0.id == "UA3200" }?.region == "14")
    #expect(map.shapes.first { $0.id == "UA8000" }?.region == "31")
    // The cities apart from their raions lie in a shape each.
    #expect(map.cities == ["1293": "UA6312", "564": "UA2306"])
    #expect(map.cities.values.allSatisfy { city in map.shapes.contains { $0.id == city } })
  }

  /// The cities the map names: Kyiv, the 23 other oblast centres, Simferopol and Sevastopol, each on land, with the
  /// English name of the official transliteration.
  @Test
  func theMapNamesTheCapitals() {
    let capitals = Fixture.map.capitals
    #expect(capitals.count == 26)
    let names = Dictionary(capitals.map { ($0.name, $0.englishName) }) { first, _ in first }
    #expect(names == [
      "Київ": "Kyiv", "Вінниця": "Vinnytsia", "Луцьк": "Lutsk", "Дніпро": "Dnipro", "Донецьк": "Donetsk",
      "Житомир": "Zhytomyr", "Ужгород": "Uzhhorod", "Запоріжжя": "Zaporizhzhia", "Івано-Франківськ": "Ivano-Frankivsk",
      "Кропивницький": "Kropyvnytskyi", "Луганськ": "Luhansk", "Львів": "Lviv", "Миколаїв": "Mykolaiv", "Одеса": "Odesa",
      "Полтава": "Poltava", "Рівне": "Rivne", "Суми": "Sumy", "Тернопіль": "Ternopil", "Харків": "Kharkiv",
      "Херсон": "Kherson", "Хмельницький": "Khmelnytskyi", "Черкаси": "Cherkasy", "Чернівці": "Chernivtsi",
      "Чернігів": "Chernihiv", "Сімферополь": "Simferopol", "Севастополь": "Sevastopol",
    ])
    for capital in capitals {
      #expect(Fixture.map.bounds.contains(capital.point), "\(capital.name)")
      // Inside a shape: the simplified coast left Sevastopol and Odesa on land.
      #expect(Fixture.map.shapes.contains { $0.path.contains(capital.point) }, "\(capital.name)")
    }
    // The easternmost name goes left of its dot, staying on the map.
    #expect(capitals.first { $0.name == "Луганськ" }?.side == .left)
  }

  /// Poltava's hromada lies in Poltava oblast's four raions. Their outline leaves out the borders between them and keeps
  /// every other stretch of theirs, so it spans the oblast.
  @Test
  func anOblastsOutlineLeavesOutItsInnerBorders() {
    let map = Fixture.map
    let poltava = map.oblast(of: "1060", in: Fixture.regions)
    #expect(poltava == ["UA5302", "UA5304", "UA5306", "UA5308"])
    let outline = map.borders(around: poltava)
    let inner = map.borders.filter { $0.shapes.count == 2 && $0.shapes.allSatisfy(poltava.contains) }
    #expect(!inner.isEmpty)
    #expect(!outline.contains { border in border.shapes.count(where: poltava.contains) > 1 })
    #expect(outline.count == map.borders.count { $0.shapes.contains(where: poltava.contains) } - inner.count)
    var path = Path()
    for border in outline { path.addPath(border.line) }
    let oblast = map.shapes.filter { poltava.contains($0.id) }.reduce(CGRect.null) { $0.union($1.path.boundingRect) }
    // Within a metre: paths keep their points in single precision.
    #expect(path.boundingRect.insetBy(dx: -1, dy: -1).contains(oblast))
    #expect(oblast.insetBy(dx: -1, dy: -1).contains(path.boundingRect))
  }

  /// The oblast over a hromada, over Kyiv and over Crimea, each with an outline: Kyiv alone, Crimea with Sevastopol and
  /// no border between them, Kyiv oblast with the Chornobyl zone and around Kyiv. The hromadas of Kharkiv and
  /// Zaporizhzhia, which the tree keeps at the top, are in their oblasts; a place the tree doesn't know has none.
  @Test
  func theOblastIsFoundForAHromadaKyivAndCrimea() throws {
    let (map, tree) = (Fixture.map, Fixture.regions)
    func oblast(_ prefix: String) -> Set<String> {
      Set(map.shapes.map(\.id).filter { $0.hasPrefix(prefix) })
    }
    let kyivOblast = try #require(tree.localities.first { $0.kind == .hromada && tree.lineage(of: $0.id).last == "14" })
    let cases: [(place: RegionID, shapes: Set<String>)] = [
      ("1060", oblast("UA53")),
      ("31", ["UA8000"]),
      ("9999", oblast("UA01").union(["UA8500"])),
      (kyivOblast.id, oblast("UA32")),
      ("1293", oblast("UA63")),
      ("564", oblast("UA23")),
    ]
    for (place, shapes) in cases {
      #expect(map.oblast(of: place, in: tree) == shapes, "\(place)")
      #expect(!map.borders(around: shapes).isEmpty, "\(place)")
    }
    #expect(oblast("UA01").count == 10 && oblast("UA32").contains("UA3200") && oblast("UA23").count == 5)
    let crimea = map.borders(around: oblast("UA01").union(["UA8500"]))
    #expect(!crimea.contains { $0.shapes.count == 2 && $0.shapes.contains("UA8500") })
    #expect(map.borders(around: oblast("UA32")).contains { $0.shapes.contains("UA8000") })
    #expect(map.oblast(of: "nowhere", in: tree).isEmpty)
  }

  @Test
  func hromadaAlertHatchesItsRaion() {
    let since = Fixture.date("2026-12-02T10:00:00Z")
    let snapshot = Snapshot(alerts: [
      Alert(region: "351", kind: .air, level: .red, since: since),
      Alert(region: "1293", kind: .air, level: .yellow, since: since),
    ])
    let areas = Fixture.map.areas(snapshot, tree: Fixture.regions, reading: .live, at: Fixture.now)
    #expect(areas["UA1208"] == .partial(.red))
    #expect(areas["UA6312"] == .partial(.yellow))
    #expect(areas.filter { $0.value != .calm }.count == 2)

    // An alert over the whole raion, or its oblast, fills it.
    let raion = Snapshot(alerts: snapshot.alerts.union([Alert(region: "22", kind: .air, level: .red, since: since)]))
    let filled = Fixture.map.areas(raion, tree: Fixture.regions, reading: .live, at: Fixture.now)
    #expect(filled["UA6312"] == .alert(.red))
    #expect(filled.filter { $0.key.hasPrefix("UA63") }.values.allSatisfy { $0 == .alert(.red) })
  }

  /// siren.pp.ua renumbers Poltava raion, 109 to 9109, and the refreshed list says so: its alerts reach Poltava's
  /// hromada, but the map's shape still names 109, which the tree no longer knows. That shape reads unknown, never calm,
  /// even under the oblast's alert.
  @Test
  func aRenumberedRaionsShapeIsUnknownNeverCalm() throws {
    var root = try #require(try JSONSerialization.jsonObject(with: PollingTests.bundledRegions()) as? [String: Any])
    var states = try #require(root["states"] as? [[String: Any]])
    let poltava = try #require(states.firstIndex { $0["regionId"] as? String == "19" })
    var raions = try #require(states[poltava]["regionChildIds"] as? [[String: Any]])
    let raion = try #require(raions.firstIndex { $0["regionId"] as? String == "109" })
    raions[raion]["regionId"] = "9109"
    states[poltava]["regionChildIds"] = raions
    root["states"] = states
    let tree = try RegionTree(json: JSONSerialization.data(withJSONObject: root))
    let since = Fixture.date("2026-12-02T10:15:00Z")

    let raionAlert = Snapshot(alerts: [Alert(region: "9109", kind: .air, level: .red, since: since)])
    #expect(raionAlert.status(of: "1060", in: tree, reading: .live, at: Fixture.now).air == .alert(.red))
    #expect(Fixture.map.areas(raionAlert, tree: tree, reading: .live, at: Fixture.now)["UA5308"] == .unknown)

    let oblastAlert = Snapshot(alerts: [Alert(region: "19", kind: .air, level: .red, since: since)])
    let areas = Fixture.map.areas(oblastAlert, tree: tree, reading: .live, at: Fixture.now)
    #expect(areas["UA5308"] == .unknown)
    #expect(["UA5302", "UA5304", "UA5306"].allSatisfy { areas[$0] == .alert(.red) })
  }

  @Test
  func mapFileStaysUnder100KB() throws {
    let url = try #require(Bundle.module.url(forResource: "ukraine", withExtension: "topojson"))
    let size = try #require(try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int)
    #expect(size <= 100_000)
  }
}
