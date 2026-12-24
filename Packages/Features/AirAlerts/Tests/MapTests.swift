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
      #expect(Fixture.map.shapes.contains { encloses($0.path, capital.point) }, "\(capital.name)")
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
    let kyivOblast = try #require(tree.places.first { $0.kind == .hromada && tree.lineage(of: $0.id).last == "14" })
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

  /// The official KATOTTH codes of the oblasts, by the names the official tree gives them: the first four characters of
  /// their shapes' P-codes. Sevastopol, UA85, has no region in the tree: Crimea's outline takes it.
  static let katotth: [String: String] = [
    "Автономна Республіка Крим": "UA01", "Вінницька область": "UA05", "Волинська область": "UA07",
    "Дніпропетровська область": "UA12", "Донецька область": "UA14", "Житомирська область": "UA18",
    "Закарпатська область": "UA21", "Запорізька область": "UA23", "Івано-Франківська область": "UA26",
    "Київська область": "UA32", "Кіровоградська область": "UA35", "Луганська область": "UA44",
    "Львівська область": "UA46", "Миколаївська область": "UA48", "Одеська область": "UA51",
    "Полтавська область": "UA53", "Рівненська область": "UA56", "Сумська область": "UA59",
    "Тернопільська область": "UA61", "Харківська область": "UA63", "Херсонська область": "UA65",
    "Хмельницька область": "UA68", "Черкаська область": "UA71", "Чернівецька область": "UA73",
    "Чернігівська область": "UA74", "м. Київ": "UA80",
  ]

  /// Every place of the official tree, each one the picker offers, hromada, raion or oblast, is outlined in its own
  /// oblast, the one the tree puts it in, an oblast in itself: all that oblast's shapes and no other, found by its
  /// name's KATOTTH code rather than the crosswalk's region ids. Kharkiv and Zaporizhzhia, which the tree keeps at the
  /// top, are in the oblasts their names give.
  @Test
  func everyPlaceIsOutlinedInItsOwnOblast() throws {
    let (map, tree) = (Fixture.map, Fixture.regions)
    let cities: [RegionID: String] = ["1293": "Харківська область", "564": "Запорізька область"]
    let places = tree.places
    #expect(places.count == 1_455 + 122 + 28)
    for place in places {
      let top = try #require(tree.lineage(of: place.id).last)
      let oblast = try #require(cities[top] ?? tree.regions[top]?.name)
      let code = try #require(Self.katotth[oblast], "\(oblast)")
      let codes = code == "UA01" ? ["UA01", "UA85"] : [code]
      let shapes = Set(map.shapes.map(\.id).filter { codes.contains(String($0.prefix(4))) })
      #expect(!shapes.isEmpty && map.oblast(of: place.id, in: tree) == shapes, "\(place.id) \(place.name)")
    }
  }

  /// Each city the map names lies in one shape, in the outline of the place it is the centre of: COD-AB's dots against
  /// the official tree's names, so the shapes are where their P-codes say. Kyiv lies in its own shape, Kharkiv and
  /// Zaporizhzhia in those of the raions the tree has them in, Sevastopol in its own, which Crimea's alerts cover; the
  /// cities without a place of their name, in their oblasts.
  @Test
  func everyCityLiesInTheOutlineOfItsPlace() throws {
    let (map, tree) = (Fixture.map, Fixture.regions)
    var shapeOf: [String: String] = [:]
    for capital in map.capitals {
      let holders = map.shapes.filter { encloses($0.path, capital.point) }.map(\.id)
      try #require(holders.count == 1, "\(capital.name): \(holders)")
      shapeOf[capital.name] = holders[0]
    }
    #expect(shapeOf["Київ"] == "UA8000" && shapeOf["Севастополь"] == "UA8500")
    for (id, name) in ["1293": "Харків", "564": "Запоріжжя"] {
      #expect(map.shapes.first { $0.id == shapeOf[name] }?.region == tree.above(id).first, "\(name)")
    }
    #expect(map.shapes.first { $0.id == "UA8500" }?.region == "9999")

    var places: [(city: String, place: RegionID)] = [
      ("Сімферополь", "9999"), ("Севастополь", "9999"), ("Донецьк", "28"), ("Луганськ", "16"),
    ]
    for capital in map.capitals {
      let name = "м. \(capital.name)"
      for place in tree.places where place.name == name || place.name.hasPrefix("\(name) та ") {
        places.append((capital.name, place.id))
      }
    }
    #expect(places.count == 26)
    #expect(Set(places.map(\.city)) == Set(map.capitals.map(\.name)))
    for (city, place) in places {
      let shape = try #require(shapeOf[city])
      #expect(map.oblast(of: place, in: tree).contains(shape), "\(city) in \(place)")
    }
  }

  /// siren.pp.ua keeps some cities out of their raion, at the top of its list: Kharkiv and Zaporizhzhia, since December
  /// 2026 Mykolaiv, and any it may move there next, here Poltava. Each is under its own alerts only. For its raion and its
  /// oblast, which the bundled list tells, it is a part: they read an alert on it alone, and hear it start and end; the map
  /// hatches the raion; and the city is outlined in its oblast and named with both, as while it was inside them.
  @Test(arguments: [("1293", "124", "22"), ("564", "149", "12"), ("926", "98", "17"), ("1060", "109", "19")])
  func aCityAtTheTopIsAPartOfItsRaionAndOblast(city: RegionID, raion: RegionID, oblast: RegionID) throws {
    let map = Fixture.map
    // The bundled list has the first two at the top already.
    let moved = Fixture.regions.regions[city]?.parent == nil ? nil : city
    let tree = try RegionTree(json: Fixture.list(settingApart: moved))
    #expect(tree.regions[city]?.parent == nil && tree.places.count == Fixture.regions.places.count)
    #expect(tree.regions[raion]?.kind == .raion && tree.regions[raion]?.parent == oblast)

    func air(_ region: RegionID) -> Snapshot {
      Snapshot(alerts: [Alert(region: region, kind: .air, level: .red, since: Fixture.date("2026-12-02T10:15:00Z"))])
    }
    func status(_ place: RegionID, _ snapshot: Snapshot) -> AreaState {
      snapshot.status(of: place, in: tree, reading: .live, at: Fixture.now).air
    }
    #expect(status(city, air(city)) == .alert(.red) && status(city, air(raion)) == .calm && status(city, air(oblast)) == .calm)
    for area in [raion, oblast] {
      #expect(status(area, air(city)) == .partial(.red), "\(area)")
      var news = News()
      let told = [Snapshot(alerts: []), air(city), Snapshot(alerts: [])].map {
        news.read($0, reading: .live, place: area, in: tree, at: Fixture.now)
      }
      #expect(told == [nil, .start(air(city).alerts, alarms: true), .end], "\(area)")
    }

    let shape = try #require(map.shapes.first { $0.region == raion })
    let areas = map.areas(air(city), tree: tree, reading: .live, at: Fixture.now)
    #expect(areas.filter { $0.value != .calm } == [shape.id: .partial(.red)])
    #expect(map.oblast(of: city, in: tree) == map.oblast(of: oblast, in: tree) && !map.oblast(of: oblast, in: tree).isEmpty)
    #expect(tree.shownParents(of: city) == [raion, oblast].compactMap { tree.regions[$0]?.shownName }.joined(separator: ", "))

    // Its raion renumbered too: the oblast still has it.
    let later = try RegionTree(json: Fixture.list(renumbering: (raion, "90\(raion)"), settingApart: moved))
    #expect(air(city).status(of: oblast, in: later, reading: .live, at: Fixture.now).air == .partial(.red))
  }

  /// The owner chose «Київська територіальна громада» and saw Chernihiv oblast outlined. The tree has no place of that
  /// name: «Київська» finds Kyiv oblast alone, which the picker now lists first for «Киї», then Kyiv, «м. Київ»,
  /// outlined alone, then «Киїнська територіальна громада», a letter away, which is in Chernihiv raion: Chernihiv
  /// oblast is its outline, as the white line showed.
  @Test
  func kyivIsOutlinedAloneAndKyinkaInChernihivOblast() {
    let (map, tree) = (Fixture.map, Fixture.regions)
    #expect(tree.places(matching: "Київська").map(\.id) == ["14"])
    #expect(tree.places(matching: "Киї").map(\.id) == ["14", "31", "1578"])
    #expect(tree.regions["31"]?.name == "м. Київ")
    #expect(map.oblast(of: "31", in: tree) == ["UA8000"])

    let kyinka = tree.lineage(of: "1578").compactMap { tree.regions[$0]?.name }
    #expect(kyinka == ["Киїнська територіальна громада", "Чернігівський район", "Чернігівська область"])
    #expect(map.oblast(of: "1578", in: tree) == Set(map.shapes.map(\.id).filter { $0.hasPrefix("UA74") }))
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
    let tree = try RegionTree(json: Fixture.list(renumbering: ("109", "9109")))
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

  /// `encloses` counts a vertex level with the point once where the border crosses the point's row there, as the
  /// UA0102–UA8500 border does at the vertex level with Sevastopol's dot, and not at all where the border only touches
  /// the row.
  @Test
  func enclosesCountsAVertexLevelWithThePointOnceOrNotAtAll() {
    func shape(_ corners: [CGPoint]) -> Path {
      var path = Path()
      path.addLines(corners)
      path.closeSubpath()
      return path
    }
    // A peak whose top touches the row of a point to its left, and of one to its right: both outside.
    let peak = shape([CGPoint(x: 10, y: 0), CGPoint(x: 20, y: 10), CGPoint(x: 30, y: 0)])
    #expect(!encloses(peak, CGPoint(x: 0, y: 10)) && !encloses(peak, CGPoint(x: 40, y: 10)))
    #expect(encloses(peak, CGPoint(x: 20, y: 5)))
    // A diamond whose side corners are level with its centre: inside there, outside either way along the row.
    let diamond = shape([CGPoint(x: 10, y: 0), CGPoint(x: 20, y: 10), CGPoint(x: 10, y: 20), CGPoint(x: 0, y: 10)])
    #expect(encloses(diamond, CGPoint(x: 10, y: 10)))
    #expect(!encloses(diamond, CGPoint(x: -5, y: 10)) && !encloses(diamond, CGPoint(x: 25, y: 10)))
    // The border crosses the point's row at a corner on one side and inside an edge on the other, as UA0102's does on
    // Sevastopol's row: outside, the corner counted once.
    let pentagon = shape([
      CGPoint(x: 10, y: 0), CGPoint(x: 30, y: 0), CGPoint(x: 30, y: 20), CGPoint(x: 10, y: 20), CGPoint(x: 5, y: 10),
    ])
    #expect(!encloses(pentagon, CGPoint(x: 0, y: 10)) && encloses(pentagon, CGPoint(x: 20, y: 10)))
  }
}

/// Whether `point` lies inside `path` by the nonzero rule, its winding number counted over the path's own lines: an edge
/// counts only while the point's row lies in its half-open span of rows, so a vertex level with the point adds one
/// crossing where the border crosses the row there, and none where it only touches it. SwiftUI's `Path.contains` on CI's macOS 26.7 counted Sevastopol's dot inside both
/// UA8500 and UA0102: the dot shares its row of the map's grid with a vertex of the border between them, 4.6 km to its
/// right, while it lies 2.4 km inside UA8500. macOS 27 counts it in UA8500 alone, as this does.
private func encloses(_ path: Path, _ point: CGPoint) -> Bool {
  var winding = 0
  var (start, last) = (CGPoint.zero, CGPoint.zero)
  func edge(to end: CGPoint) {
    let side = (end.x - last.x) * (point.y - last.y) - (point.x - last.x) * (end.y - last.y)
    if last.y <= point.y {
      if end.y > point.y, side > 0 { winding += 1 }
    } else if end.y <= point.y, side < 0 {
      winding -= 1
    }
    last = end
  }
  path.forEach { element in
    switch element {
    case let .move(to: corner):
      // A subpath left open is filled as closed.
      if last != start { edge(to: start) }
      (start, last) = (corner, corner)
    case let .line(to: corner):
      edge(to: corner)
    case .closeSubpath:
      edge(to: start)
    case .quadCurve, .curve:
      Issue.record("The map's paths hold only lines.")
    }
  }
  if last != start { edge(to: start) }
  return winding != 0
}
