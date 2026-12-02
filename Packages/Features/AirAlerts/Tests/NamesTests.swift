import Testing

@testable import FeatureAirAlerts

/// Names in English and the locality search.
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
    let kamianske = "300"
    for query in ["камʼянське", "КАМ'ЯНСЬКЕ", "Кам’янське", "kamianske", " KamiAnske "] {
      #expect(Fixture.regions.localities(matching: query).map(\.id) == [kamianske], "\(query)")
    }
    // Hromadas and the places without any, never a raion or an oblast.
    let all = Fixture.regions.localities(matching: "")
    #expect(all.count == 1_455 + 4)
    #expect(all.allSatisfy { $0.kind == .hromada || ["31", "564", "1293", "9999"].contains($0.id) })
    // In Ukrainian order, «Є» between «Е» and «Ж», «І» between «З» and «К», where code points put both before «А».
    let firsts = all.map(\.name.first)
    let positions = ["А", "Е", "Є", "Ж", "З", "І", "К"].map { letter in firsts.firstIndex(of: Character(letter)) ?? -1 }
    #expect(!positions.contains(-1) && positions == positions.sorted(), "\(positions)")
    #expect(Fixture.regions.localities(matching: "полтав").map(\.id).contains("1060"))
  }
}
