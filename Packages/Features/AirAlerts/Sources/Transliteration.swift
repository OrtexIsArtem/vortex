/// Ukrainian in Latin letters by the official table of 2010 (Cabinet of Ministers resolution No. 55 of 27 January 2010):
/// «Знам'янка» is "Znamianka". Characters other than Ukrainian letters stay as they are.
enum Transliteration {
  static func latin(_ text: String) -> String {
    var result = ""
    var previous: Character?
    for character in text {
      let lower = Character(character.lowercased())
      guard var latin = table[lower] else {
        result.append(character)
        previous = character
        continue
      }
      // A word starts after anything but a letter or an apostrophe: «Знам'янка» has no word inside.
      let startsWord = previous.map { !$0.isLetter && apostrophes[$0] == nil } ?? true
      if startsWord, let initial = initials[lower] {
        latin = initial
      } else if lower == "г", previous.map({ Character($0.lowercased()) }) == "з" {
        // «зг» is "zgh", so it never reads as «ж».
        latin = "gh"
      }
      result += character.isUppercase ? latin.prefix(1).uppercased() + latin.dropFirst() : latin
      previous = character
    }
    return result
  }

  private static let table: [Character: String] = [
    "а": "a", "б": "b", "в": "v", "г": "h", "ґ": "g", "д": "d", "е": "e", "є": "ie", "ж": "zh", "з": "z", "и": "y",
    "і": "i", "ї": "i", "й": "i", "к": "k", "л": "l", "м": "m", "н": "n", "о": "o", "п": "p", "р": "r", "с": "s",
    "т": "t", "у": "u", "ф": "f", "х": "kh", "ц": "ts", "ч": "ch", "ш": "sh", "щ": "shch", "ь": "", "ю": "iu",
    "я": "ia",
  ].merging(apostrophes) { $1 }

  /// The letters written otherwise at the start of a word.
  private static let initials: [Character: String] = ["є": "ye", "ї": "yi", "й": "y", "ю": "yu", "я": "ya"]

  /// Dropped: ', ’ and ʼ.
  private static let apostrophes: [Character: String] = ["'": "", "\u{2019}": "", "\u{02BC}": ""]
}
