import Foundation

/// An official Ukraine Alarm region id, as siren.pp.ua writes it: "19" for Poltava oblast, "1060" for Poltava's hromada.
typealias RegionID = String

/// A place in the official region tree.
struct Region: Equatable, Sendable, Identifiable {
  /// In the picker's order: oblasts first, then raions, then hromadas.
  enum Kind: Equatable, Sendable, Comparable {
    /// An oblast, or a place the tree keeps apart at the top: Kyiv, Crimea and the cities out of their raions, as Kharkiv
    /// (`RegionTree.cities`).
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
  /// them (Kyiv, Crimea and the `cities`), then the raions, then the hromadas, each kind in Ukrainian order.
  let places: [Region]
  /// The cities the list keeps at the top, out of the raion they lie in, each with that raion and its oblast: Kharkiv,
  /// Zaporizhzhia, and any siren.pp.ua has moved there since the bundled list, as Mykolaiv in December 2026. Such a city
  /// is under its own alerts only; for its raion and its oblast it is a part.
  let cities: [RegionID: [RegionID]]
  /// Each place's Ukrainian and English names as the search reads them, in `places`' order: read once, with the tree.
  private let names: [[String]]
  /// The stem of the adjective that names a city's oblast and raion, by the city's name as the search reads a query, in
  /// Ukrainian and in English: «чернівецьк» for «чернівці» and "chernivetsk" for "chernivtsi", as the tree's
  /// «м. Чернівці та Чернівецька територіальна громада» gives them. Read once, with the tree.
  private let adjectives: [String: [String]]
  /// Each oblast's raions and each raion's hromadas.
  private let children: [RegionID: [RegionID]]

  /// The tree of a list siren.pp.ua served; the bundled one, read too, tells where its `cities` lie.
  init(json: Data) throws {
    try self.init(json: json, bundled: .bundled())
  }

  private init(json: Data, bundled: RegionTree?) throws {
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
    // A city at the top lies where the bundled list has it; where that one's own two lie is known by hand.
    cities = bundled.map { bundled in
      regions.filter { $0.value.parent == nil }.mapValues { bundled.above($0.id) }.filter { !$0.value.isEmpty }
    } ?? ["1293": ["124", "22"], "564": ["149", "12"]]
    places = regions.values.sorted { a, b in
      if a.kind != b.kind { return a.kind < b.kind }
      // Hromadas of one name in different oblasts keep one order.
      switch a.name.compare(b.name, options: .caseInsensitive, locale: Self.ukrainian) {
      case .orderedSame: return a.id < b.id
      case let order: return order == .orderedAscending
      }
    }
    names = places.map { [Self.searchable($0.name), Self.searchable($0.englishName)] }
    var adjectives: [String: [String]] = [:]
    for place in places {
      guard let match = place.name.prefixMatch(of: /м\. (.+?) та (\S+)/) else { continue }
      let (city, adjective) = (String(match.1), String(match.2))
      for (name, word) in [(city, adjective), (Transliteration.latin(city), Transliteration.latin(adjective))] {
        if let stem = Self.stem(of: Self.searchable(word)) { adjectives[Self.query(name), default: []].append(stem) }
      }
    }
    self.adjectives = adjectives
  }

  /// The tree the feature ships.
  static func bundled() throws -> RegionTree {
    guard let url = Bundle.module.url(forResource: "regions", withExtension: "json") else {
      throw CocoaError(.fileNoSuchFile)
    }
    return try RegionTree(json: Data(contentsOf: url), bundled: nil)
  }

  /// The region and the regions above it: a hromada, its raion and its oblast.
  func lineage(of id: RegionID) -> [RegionID] {
    var lineage = [id]
    while let parent = regions[lineage[lineage.count - 1]]?.parent {
      lineage.append(parent)
    }
    return lineage
  }

  /// The places a place lies in, the nearest first: a hromada's raion and oblast, one of the `cities`' too, a raion's
  /// oblast; none for an oblast.
  func above(_ id: RegionID) -> [RegionID] {
    cities[id] ?? Array(lineage(of: id).dropFirst())
  }

  /// The places inside an area, whose alerts are alerts on a part of it: an oblast's raions and their hromadas, a
  /// raion's hromadas; and the `cities` that lie in it, where the map hatches them. A hromada has none.
  func parts(of area: RegionID) -> Set<RegionID> {
    var parts: Set<RegionID> = []
    var next = [area]
    while let id = next.popLast() {
      let inside = (children[id] ?? []) + cities.filter { $0.value.contains(id) }.map(\.key)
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

  /// The places whose Ukrainian or English name holds `query`, in any case, with any apostrophe and with or without a
  /// final «ь», which the Latin name lacks («камʼянське» and "kamianske" both find «Кам’янське», «умань» finds what
  /// "uman" does): first those where it starts a word, as «Київ» in «м. Київ»; then the oblasts and raions where a word
  /// starts with one of its stems, so a city's name finds those named after it: the query less the vowels it ends in,
  /// «Полтавська» for «полтава», and the stem of a city's adjective, by the tree's «м. Чернівці та Чернівецька
  /// територіальна громада», «Чернівецька» for «чернівці» and "Chernivetska" for "chernivtsi"; never a hromada, as «стр»
  /// for «стрий» would bring «Стрижавська»; then those where it is inside a word; each in the picker's order.
  func places(matching query: String) -> [Region] {
    let query = Self.query(query)
    guard !query.isEmpty else { return places }
    let stems = [Self.stem(of: query)].compactMap { $0 } + (adjectives[query] ?? [])
    var startingAWord: [Region] = [], startingAStem: [Region] = [], inside: [Region] = []
    for (place, names) in zip(places, names) {
      let stems = place.kind == .hromada ? [] : stems
      // Only the names that hold the query, or a stem, are read for a word it starts.
      guard names.contains(where: { name in name.contains(query) || stems.contains { name.contains($0) } }) else { continue }
      if names.contains(where: { Self.word(in: $0, startsWith: query) }) {
        startingAWord.append(place)
      } else if names.contains(where: { name in stems.contains { Self.word(in: name, startsWith: $0) } }) {
        startingAStem.append(place)
      } else if names.contains(where: { $0.contains(query) }) {
        inside.append(place)
      }
    }
    return startingAWord + startingAStem + inside
  }

  /// "Тестовий регіон", which the source lists among the oblasts.
  static let testRegion: RegionID = "0"
  private static let ukrainian = Locale(identifier: "uk")

  private static func searchable(_ text: String) -> String {
    String(text.lowercased().map { $0 == "\u{2019}" || $0 == "\u{02BC}" ? "'" : $0 })
  }

  /// A query as the search reads it: trimmed, searchable, and less a final «ь», as the Latin name has none.
  private static func query(_ text: String) -> String {
    let query = searchable(text.trimmingCharacters(in: .whitespaces))
    return query.last == "ь" ? String(query.dropLast()) : query
  }

  /// The text less the vowels it ends in, while its last word keeps three letters: a query's, «полтав» for «полтава»,
  /// "vinnyts" for "vinnytsia", or an adjective's, «чернівецьк» for «чернівецька»; nil when it ends in no vowel, or for
  /// a short word, as «ки» in «м. ки».
  private static func stem(of text: String) -> String? {
    let stem = text.dropLast(text.reversed().prefix(while: vowels.contains).count)
    guard stem.count < text.count, stem.reversed().prefix(while: \.isLetter).count >= 3 else { return nil }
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
