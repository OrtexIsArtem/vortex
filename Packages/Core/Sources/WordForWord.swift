import Foundation

/// What a click allows stands on a card whole and plain, or that card can't allow it. One rule for every feature.
extension NotchCard.Box {
  /// `text` line by line; what draws nothing is written out, as `⟨U+202E⟩`.
  public static func wordForWord(_ text: String, _ kind: Line.Kind = .plain) -> [Line] {
    text.withHiddenWrittenOut.split(separator: "\n", omittingEmptySubsequences: false).map { .init(text: String($0), kind: kind) }
  }

  /// No more than a person reads through, nothing that turns the order in which the letters around it are drawn, no heap of
  /// marks that covers the lines around it, and little that is put together of parts, as emoji, flags and the letters of
  /// India are: that is drawn slowly, a long line of flags for minutes.
  public static func canShow(_ lines: [Line]) -> Bool {
    let text = lines.map(\.text).joined(separator: "\n"), letters = text.unicodeScalars
    return lines.count <= 200 && letters.count <= 20_000 && text.utf16.count - text.count <= 500
      && !letters.contains { scalar in rightToLeft.contains { $0.contains(scalar.value) } }
      && !text.contains { $0.unicodeScalars.count { $0.properties.canonicalCombiningClass.rawValue >= 200 } > 3 }
  }

  /// Hebrew, Arabic and their kin.
  private static let rightToLeft: [ClosedRange<UInt32>] = [
    0x0590...0x08FF, 0xFB1D...0xFDFF, 0xFE70...0xFEFC, 0x10800...0x10FFF, 0x1E800...0x1EFFF,
  ]
}

extension NotchCard {
  /// One line that hides nothing and is no longer than so many letters, as `longestTitle`: what a click says or answers
  /// stands on the card as it is, or nothing can be clicked.
  public static func canShow(_ text: String, upTo length: Int) -> Bool {
    let lines = Box.wordForWord(text)
    return lines.map(\.text) == [text] && Box.canShow(lines) && text.unicodeScalars.count <= length && !text.allSatisfy(\.isWhitespace)
  }
}

extension String {
  /// What draws nothing but a line's end or a gap would hide what is really asked: `⟨U+202E⟩`.
  public var withHiddenWrittenOut: String {
    unicodeScalars.reduce(into: "") { text, scalar in
      if scalar.isHidden { text += String(format: "⟨U+%04X⟩", scalar.value) } else { text.unicodeScalars.append(scalar) }
    }
  }
}

extension Unicode.Scalar {
  fileprivate var isHidden: Bool {
    switch properties.generalCategory {
    case .control: self != "\n" && self != "\t"
    // Of those that mean nothing by themselves some draw nothing.
    case .format, .lineSeparator, .paragraphSeparator, .privateUse, .unassigned: true
    // An empty Braille cell and the place of an object that isn't there.
    default: properties.isDefaultIgnorableCodePoint || self == "\u{2800}" || self == "\u{FFFC}"
    }
  }
}
