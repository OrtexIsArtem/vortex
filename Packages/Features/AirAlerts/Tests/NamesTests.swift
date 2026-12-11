import Testing

@testable import FeatureAirAlerts

/// Names in English and the picker's search.
struct NamesTests {
  @Test
  func transliterationFollowsTheOfficial2010Table() {
    // The resolution's own examples.
    let examples = [
      "Згорани": "Zghorany", "Єнакієве": "Yenakiieve", "Їжакевич": "Yizhakevych", "Стрий": "Stryi",
      "Корюківка": "Koriukivka", "Знам'янка": "Znamianka", "Щербухи": "Shcherbukhy", "Гадяч": "Hadiach",
      "Ґорґани": "Gorgany", "Короп'є": "Koropie", "Кадиївка": "Kadyivka", "Йосипівка": "Yosypivka", "Юрій": "Yurii",
      "Ічня": "Ichnia", "Біла Церква": "Bila Tserkva", "Гоща": "Hoshcha", "Розгон": "Rozghon",
    ]
    for (ukrainian, latin) in examples {
      #expect(Transliteration.latin(ukrainian) == latin)
    }
    // Every apostrophe goes, a hyphen starts a word, and what isn't Ukrainian stays.
    #expect(Transliteration.latin("м. Кам’янське та Кам’янська територіальна громада") == "m. Kamianske ta Kamianska terytorialna hromada")
    #expect(Transliteration.latin("Юр'ївська, Мала-Ялта, 12 B") == "Yurivska, Mala-Yalta, 12 B")
    #expect(Fixture.regions.regions["1060"]?.englishName == "m. Poltava ta Poltavska terytorialna hromada")
  }

  @Test
  func searchMatchesBothLanguagesIgnoringCaseAndApostrophes() {
    // Kamianske's hromada, then the raion named after it, and no hromada «кам'янськ» starts.
    for query in ["kamianske", "камʼянське", "КАМ'ЯНСЬКЕ", "Кам’янське", " KamiAnske "] {
      #expect(Fixture.regions.places(matching: query).map(\.id) == ["300", "42"], "\(query)")
    }
    #expect(Fixture.regions.places(matching: "полтав").map(\.id) == ["19", "109", "1060"])
  }

  /// The picker offers every place of the tree: the 24 oblasts with Kyiv, Kharkiv, Zaporizhzhia and Crimea, which the
  /// tree keeps beside them, every raion and every hromada; never the test region. Oblasts first, then raions, then
  /// hromadas, each in Ukrainian order.
  @Test
  func thePickerOffersEveryOblastRaionAndHromada() {
    let all = Fixture.regions.places(matching: "")
    #expect(all.count == 1_605)
    #expect(Set(all.map(\.id)) == Set(Fixture.regions.regions.keys))
    #expect(all.filter { $0.kind == .oblast }.count == 28)
    #expect(all.filter { $0.kind == .raion }.count == 122)
    #expect(!all.contains { $0.id == "0" || $0.name == "Тестовий регіон" })
    #expect(all.map(\.kind) == all.map(\.kind).sorted())
    // In Ukrainian order, «Є» between «Е» and «Ж», «І» between «З» and «К», where code points put both before «А».
    let firsts = all.filter { $0.kind == .hromada }.map(\.name.first)
    let positions = ["А", "Е", "Є", "Ж", "З", "І", "К"].map { letter in firsts.firstIndex(of: Character(letter)) ?? -1 }
    #expect(!positions.contains(-1) && positions == positions.sorted(), "\(positions)")
  }

  /// Places where the query starts a word come first, then those where it is inside a word; within each, oblasts, then
  /// raions, then hromadas. «Київ» finds Kyiv oblast and Kyiv; «карп» a hromada it starts before the oblast it is
  /// inside; English names by the same rules.
  @Test
  func searchPutsWordStartsFirstThenOblastsRaionsAndHromadas() {
    let tree = Fixture.regions
    #expect(tree.regions["14"]?.name == "Київська область" && tree.regions["31"]?.name == "м. Київ")
    #expect(tree.places(matching: "Київ").map(\.id) == ["14", "31"])
    // "kyi" starts Kyivska oblast's, m. Kyiv's and Kyinska's words, and is inside every "…skyi raion" after them.
    let kyi = tree.places(matching: "kyi")
    #expect(kyi.prefix(3).map(\.id) == ["14", "31", "1578"])
    #expect(kyi.dropFirst(3).contains { $0.englishName == "Poltavskyi raion" })
    #expect(tree.places(matching: "карп").map { tree.regions[$0.id]?.name } == ["Карпівська територіальна громада", "Закарпатська область"])
    // A query of two words, and one after a hyphen.
    #expect(tree.places(matching: "м. київ").map(\.id) == ["31"])
    #expect(tree.places(matching: "франківськ").first?.name == "Івано-Франківська область")
  }

  /// A city's name finds the oblast and the raion named after it, in Latin as in Cyrillic, after the places it starts a
  /// word of itself: Poltava's hromada, then «Полтавська область» and «Полтавський район», whose words start with it less
  /// the vowels it ends in; Chernivtsi's, then «Чернівецька область» and «Чернівецький район», whose words start with the
  /// adjective the tree names the city with, «м. Чернівці та Чернівецька територіальна громада». A final «ь» counts as
  /// absent, as the Latin name has none: «умань» finds what "uman" does, Uman's raion and hromada, then «Цуманська»,
  /// which holds both. No stem finds a hromada: «стр», «стрий»'s, starts «Стрижавська» and «Стрілківська». A short word
  /// keeps its vowels: «Киї» finds what it found. Each query finds these places and no others; "stryi" starts a word of
  /// "Stryivska" too, «Стриївська», whose «ї» inside a word is "i" in Latin.
  @Test(arguments: [(String, [RegionID])]([
    ("poltava", ["1060", "19", "109"]), ("Полтава", ["1060", "19", "109"]), (" POLTAVA ", ["1060", "19", "109"]),
    ("vinnytsia", ["155", "4", "36"]), ("суми", ["1187", "20", "114"]), ("хмельницький", ["134", "1400", "3"]),
    ("Киї", ["14", "31", "1578"]),
    ("uman", ["151", "1447", "231"]), ("умань", ["151", "1447", "231"]),
    ("korosten", ["58", "480"]), ("коростень", ["58", "480"]),
    ("chernivtsi", ["1542", "26", "137"]), ("чернівці", ["1542", "26", "137"]),
    ("zaporizhzhia", ["564", "12", "149"]), ("запоріжжя", ["564", "12", "149"]),
    ("kremenchuk", ["1088", "107"]), ("кременчук", ["1088", "107"]),
    ("bila tserkva", ["711", "73"]), ("біла церква", ["711", "73"]),
    ("stryi", ["89", "890", "473"]), ("стрий", ["89", "890"]),
    ("kamianske", ["300", "42"]), ("кам’янське", ["300", "42"]),
  ]))
  func aCitysNameFindsTheOblastAndRaionNamedAfterIt(query: String, found: [RegionID]) {
    #expect(Fixture.regions.places(matching: query).map(\.id) == found)
  }

  /// Every city the tree names with its adjective, «м. Чернівці та Чернівецька територіальна громада», finds the oblasts
  /// and raions a word of whose that adjective less its «а» starts, «Чернівецька область» and «Чернівецький район», by
  /// its Ukrainian name and by its English one, "Chernivtsi": 87 cities in each language have one.
  @Test
  func everyCityFindsTheOblastsAndRaionsNamedWithItsAdjective() {
    let tree = Fixture.regions
    var tied = 0
    for city in cityAdjectives(in: tree) {
      let named = tree.places.filter { place in
        place.kind != .hromada && [place.name, place.englishName].contains { startsAWord(city.stem, in: searchable($0)) }
      }
      let found = Set(tree.places(matching: city.name).map(\.id))
      for place in named {
        #expect(found.contains(place.id), "\(city.name): \(place.name)")
      }
      if !named.isEmpty { tied += 1 }
    }
    #expect(tied == 2 * 87)
  }

  /// The tree reads each name for the search once, not at every letter typed: what the search finds stays what its rule
  /// says, read here the slow way, every name anew, letter by letter through names in both languages.
  @Test
  func theSearchFindsWhatItsRuleSaysAtEveryLetter() {
    let tree = Fixture.regions
    let cities = cityAdjectives(in: tree)
    for word in ["Полтава", "м. Київ", "Кам’янське", "KYIV", "zaporizh", "Vinnytsia", "Коростень", "Chernivtsi"] {
      for end in word.indices {
        let typed = String(word[...end])
        let query = lessAFinalSoftSign(searchable(typed.trimmingCharacters(in: .whitespaces)))
        // Its stems, which find oblasts and raions alone: the query less the vowels it ends in, while its last word
        // keeps three letters, and the adjective of a city it names.
        var stem = query
        while let last = stem.last, "аеєиіїоуюяйaeiouy".contains(last) { stem.removeLast() }
        var stems = stem != query && stem.reversed().prefix(while: \.isLetter).count >= 3 ? [stem] : []
        stems += cities.filter { lessAFinalSoftSign(searchable($0.name)) == query }.map(\.stem)
        var starting: [Region] = [], stemmed: [Region] = [], inside: [Region] = []
        for place in tree.places {
          let names = [place.name, place.englishName].map(searchable)
          if names.contains(where: { startsAWord(query, in: $0) }) {
            starting.append(place)
          } else if place.kind != .hromada, names.contains(where: { name in stems.contains { startsAWord($0, in: name) } }) {
            stemmed.append(place)
          } else if names.contains(where: { $0.contains(query) }) {
            inside.append(place)
          }
        }
        #expect(!starting.isEmpty && tree.places(matching: typed) == starting + stemmed + inside, "\(typed)")
      }
    }
  }

  /// The places above a place, as its row in the picker and the tab write them: a hromada's raion and oblast, a raion's
  /// oblast, nothing for an oblast or Kyiv. Kharkiv and Zaporizhzhia, which the tree keeps at the top, get the raion
  /// and oblast they lie in, as Poltava's city does.
  @Test
  func thePlacesAboveAPlaceAreNamed() {
    let tree = Fixture.regions
    let name = { (id: RegionID) in tree.regions[id]?.shownName ?? id }
    #expect(tree.shownParents(of: "1578") == "\(name("140")), \(name("25"))")
    #expect(tree.shownParents(of: "140") == name("25"))
    #expect(tree.shownParents(of: "25") == nil && tree.shownParents(of: "31") == nil)
    #expect(tree.shownParents(of: "1293") == "\(name("124")), \(name("22"))")
    #expect(tree.shownParents(of: "564") == "\(name("149")), \(name("12"))")
  }

  /// Where alerts started, as a notification says it: their strongest level, and the first place at that level in the
  /// picker's order, then how many more. «Дніпровський район» comes before «Криворізький район», but only Kryvyi Rih's
  /// alert is red.
  @Test
  func whereAlertsStartedIsNamedAtTheirStrongestLevel() {
    let tree = Fixture.regions
    let name = { (id: RegionID) in tree.regions[id]?.shownName ?? id }
    func air(_ region: RegionID, _ level: Alert.Level) -> Alert {
      Alert(region: region, kind: .air, level: level, since: Fixture.date("2026-12-02T10:16:00Z"))
    }
    let started = tree.alerted(by: [air("44", .yellow), air("46", .red)], at: Fixture.now)
    #expect(started?.level == .red)
    #expect(started?.places.map(\.id) == ["46", "44"])
    #expect(tree.alerted(by: [air("44", .yellow)], at: Fixture.now)?.level == .yellow)

    // «Кременчуцький район» comes first in Ukrainian order among three at one level.
    let three = tree.alerted(by: [air("106", .red), air("107", .red), air("108", .red)], at: Fixture.now)?.places.shownNames
    #expect(three?.hasPrefix(name("107")) == true && three != name("107"))
    #expect(three?.contains(name("106")) == false && three?.contains(name("108")) == false)
    #expect(tree.places.filter { $0.id == "75" }.shownNames == name("75"))
    #expect(tree.alerted(by: [air("nowhere", .red)], at: Fixture.now)?.places.shownNames == nil)
    #expect(tree.alerted(by: [], at: Fixture.now) == nil)
  }
}

/// A name as the search reads it, the slow way: in lower case, with ’ and ʼ as '.
private func searchable(_ text: String) -> String {
  String(text.lowercased().map { $0 == "’" || $0 == "ʼ" ? "'" : $0 })
}

/// A query less a final «ь», which counts as absent.
private func lessAFinalSoftSign(_ query: String) -> String {
  query.last == "ь" ? String(query.dropLast()) : query
}

/// Whether `query` starts a word of `name`, the slow way: at its start, or after anything but a letter or an apostrophe.
private func startsAWord(_ query: String, in name: String) -> Bool {
  name.indices.contains { index in
    let previous = index == name.startIndex ? nil : name[name.index(before: index)]
    return (previous.map { !$0.isLetter && $0 != "'" } ?? true) && name[index...].hasPrefix(query)
  }
}

/// Each city the tree names with its adjective, read anew from «м. Чернівці та Чернівецька територіальна громада» and
/// from its English name, "m. Chernivtsi ta Chernivetska terytorialna hromada": the city's name as written, and the
/// adjective less its «а» as the search reads it.
private func cityAdjectives(in tree: RegionTree) -> [(name: String, stem: String)] {
  tree.places.flatMap { place in
    [place.name.prefixMatch(of: /м\. (.+?) та (\S+)/), place.englishName.prefixMatch(of: /m\. (.+?) ta (\S+)/)]
      .compactMap { match in match.map { (name: String($0.1), stem: searchable(String($0.2.dropLast()))) } }
  }
}
