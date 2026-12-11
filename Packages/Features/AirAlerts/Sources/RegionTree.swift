import Foundation

/// An official Ukraine Alarm region id, as siren.pp.ua writes it: "19" for Poltava oblast, "1060" for Poltava's hromada.
typealias RegionID = String

/// A place in the official region tree.
struct Region: Equatable, Sendable, Identifiable {
  /// In the picker's order: oblasts first, then raions, then hromadas.
  enum Kind: Equatable, Sendable, Comparable {
    /// An oblast, or a place the tree keeps apart at the top: Kyiv, Kharkiv, Zaporizhzhia and Crimea.
    case oblast
    case raion
    case hromada
  }

  let id: RegionID
  let kind: Kind
  let parent: RegionID?
  /// In Ukrainian, as the source writes it: «м. Полтава та Полтавська територіальна громада».
  let name: String
  /// The source's English name, or else the official transliteration of `name`.
  let englishName: String
}

/// The official Ukraine Alarm region tree: oblasts, their raions and the raions' hromadas, 1,605 places. The feature
/// bundles a copy of `GET https://siren.pp.ua/api/v3/regions` (Resources/regions.json).
struct RegionTree: Equatable, Sendable {
  let regions: [RegionID: Region]
  /// The places a person can pick, every one, in the picker's order: the oblasts and the places the tree keeps beside
  /// them (Kyiv, Kharkiv, Zaporizhzhia and Crimea), then the raions, then the hromadas, each kind in Ukrainian order.
  let places: [Region]
  /// Each place's Ukrainian and English names as the search reads them, in `places`' order: read once, with the tree.
  private let names: [[String]]
  /// Each oblast's raions and each raion's hromadas.
  private let children: [RegionID: [RegionID]]

  init(json: Data) throws {
    var regions: [RegionID: Region] = [:]
    var children: [RegionID: [RegionID]] = [:]
    func add(_ node: Node, parent: RegionID?) throws {
      guard let kind = Node.kinds[node.regionType], !node.regionId.isEmpty else {
        throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Region \(node.regionId) of type \(node.regionType)"))
      }
      // Each id once: then every region's parent is the one it is listed under, so it is present, and no lineage loops.
      guard regions[node.regionId] == nil else {
        throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Region \(node.regionId) listed twice"))
      }
      let english = node.regionEngName.flatMap { $0.isEmpty ? nil : $0 } ?? Transliteration.latin(node.regionName)
      regions[node.regionId] = Region(id: node.regionId, kind: kind, parent: parent, name: node.regionName, englishName: english)
      if let parent { children[parent, default: []].append(node.regionId) }
      for child in node.regionChildIds ?? [] {
        try add(child, parent: node.regionId)
      }
    }
    for state in try JSONDecoder().decode(Root.self, from: json).states where state.regionId != Self.testRegion {
      try add(state, parent: nil)
    }
    guard !regions.isEmpty else {
      throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "No regions"))
    }
    self.regions = regions
    self.children = children
    places = regions.values.sorted { a, b in
      if a.kind != b.kind { return a.kind < b.kind }
      // Hromadas of one name in different oblasts keep one order.
      switch a.name.compare(b.name, options: .caseInsensitive, locale: Self.ukrainian) {
      case .orderedSame: return a.id < b.id
      case let order: return order == .orderedAscending
      }
    }
    names = places.map { [Self.searchable($0.name), Self.searchable($0.englishName)] }
  }

  /// The tree the feature ships.
  static func bundled() throws -> RegionTree {
    guard let url = Bundle.module.url(forResource: "regions", withExtension: "json") else {
      throw CocoaError(.fileNoSuchFile)
    }
    return try RegionTree(json: Data(contentsOf: url))
  }

  /// The region and the regions above it: a hromada, its raion and its oblast.
  func lineage(of id: RegionID) -> [RegionID] {
    var lineage = [id]
    while let parent = regions[lineage[lineage.count - 1]]?.parent {
      lineage.append(parent)
    }
    return lineage
  }

  /// The places inside an area, whose alerts are alerts on a part of it: an oblast's raions and their hromadas, a
  /// raion's hromadas; and Kharkiv and Zaporizhzhia, which the tree keeps at the top, inside the raion they lie in and
  /// its oblast, where the map hatches them. A hromada has none.
  func parts(of area: RegionID) -> Set<RegionID> {
    var parts: Set<RegionID> = []
    var next = [area]
    while let id = next.popLast() {
      let inside = (children[id] ?? []) + Self.cities.filter { $0.value == id }.map(\.key)
      parts.formUnion(inside)
      next += inside
    }
    return parts
  }

  /// Whether alerts on these regions cover all of an area: one on it or a region above it, or ones covering each of its
  /// raions or hromadas, as the official tree often declares an oblast's alert raion by raion.
  func isCovered(_ area: RegionID, by alerted: Set<RegionID>) -> Bool {
    func covered(_ id: RegionID) -> Bool {
      if alerted.contains(id) { return true }
      guard let inside = children[id], !inside.isEmpty else { return false }
      return inside.allSatisfy(covered)
    }
    return lineage(of: area).contains(where: alerted.contains) || covered(area)
  }

  /// The places whose Ukrainian or English name holds `query`, in any case and with any apostrophe («камʼянське» and
  /// "kamianske" both find «Кам’янське»): first those where it starts a word, as «Київ» in «м. Київ»; then the oblasts
  /// and raions where it starts one less the vowels it ends in, as a city's name starts its oblast's and raion's,
  /// «Полтавська» for «полтава» and "Poltavska" for "poltava", never a hromada, as «стр» for «стрий» would bring
  /// «Стрижавська»; then those where it is inside a word; each in the picker's order.
  func places(matching query: String) -> [Region] {
    let query = Self.searchable(query.trimmingCharacters(in: .whitespaces))
    guard !query.isEmpty else { return places }
    let stem = Self.stem(of: query)
    var startingAWord: [Region] = [], startingItsStem: [Region] = [], inside: [Region] = []
    // Only the places whose names hold the query, or its stem, are read for a word it starts.
    for (place, names) in zip(places, names) where names.contains(where: { $0.contains(stem ?? query) }) {
      if names.contains(where: { Self.word(in: $0, startsWith: query) }) {
        startingAWord.append(place)
      } else if let stem, place.kind != .hromada, names.contains(where: { Self.word(in: $0, startsWith: stem) }) {
        startingItsStem.append(place)
      } else if names.contains(where: { $0.contains(query) }) {
        inside.append(place)
      }
    }
    return startingAWord + startingItsStem + inside
  }

  /// Kharkiv and Zaporizhzhia, which the tree keeps at the top, by the raion each lies in: MapTools' CITIES, which the
  /// map's crosswalk holds too, and a test checks the two agree.
  static let cities: [RegionID: RegionID] = ["1293": "124", "564": "149"]

  /// "Тестовий регіон", which the source lists among the oblasts.
  private static let testRegion: RegionID = "0"
  private static let ukrainian = Locale(identifier: "uk")

  private static func searchable(_ text: String) -> String {
    String(text.lowercased().map { $0 == "\u{2019}" || $0 == "\u{02BC}" ? "'" : $0 })
  }

  /// The query less the vowels it ends in, «полтав» for «полтава», "vinnyts" for "vinnytsia", while its last word keeps
  /// three letters; nil when it ends in no vowel, or for a short word, as «ки» in «м. ки».
  private static func stem(of query: String) -> String? {
    let stem = query.dropLast(query.reversed().prefix(while: vowels.contains).count)
    guard stem.count < query.count, stem.reversed().prefix(while: \.isLetter).count >= 3 else { return nil }
    return String(stem)
  }

  /// Ukrainian and Latin vowels, and «й», with which «-ий» ends as "-yi" does.
  private static let vowels = Set("аеєиіїоуюяйaeiouy")

  /// Whether `query` starts a word of `name`, searchable both: a word starts after anything but a letter or an
  /// apostrophe, so «янська» starts none in «кам'янська».
  private static func word(in name: String, startsWith query: String) -> Bool {
    var previous: Character?
    for index in name.indices {
      if previous.map({ !$0.isLetter && $0 != "'" }) ?? true, name[index...].hasPrefix(query) { return true }
      previous = name[index]
    }
    return false
  }

  private struct Root: Decodable {
    let states: [Node]
  }

  private struct Node: Decodable {
    static let kinds: [String: Region.Kind] = ["State": .oblast, "District": .raion, "Community": .hromada]

    let regionId: RegionID
    let regionName: String
    let regionType: String
    let regionEngName: String?
    let regionChildIds: [Node]?
  }
}
