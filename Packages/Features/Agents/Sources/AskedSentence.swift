import Foundation

extension String {
  /// The answer's last sentence, if it asks something: only the last line counts, and it ends with "?".
  var askedSentence: String? {
    let lines = split(whereSeparator: \.isNewline)
    guard let line = lines.last(where: { !$0.allSatisfy(\.isWhitespace) }) else { return nil }
    let text = String(line).withoutMarkdown.trimmingCharacters(in: .whitespaces)
    guard text.hasSuffix("?") else { return nil }
    var sentence: String?
    text.enumerateSubstrings(in: text.startIndex..., options: .bySentences) { found, _, _, _ in sentence = found }
    return sentence?.trimmingCharacters(in: .whitespaces)
  }

  /// The words alone, line by line: Markdown's marks taken off.
  var withoutMarkdown: String {
    split(separator: "\n", omittingEmptySubsequences: false).map { line in
      let line = String(line.trimmingPrefix(/\s*(?:(?:#{1,6}|>|[-*+]|\d+[.)])\s+)+/))
      let words = try? AttributedString(
        markdown: line, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
      )
      return words.map { String($0.characters) } ?? line
    }
    .joined(separator: "\n")
  }
}
