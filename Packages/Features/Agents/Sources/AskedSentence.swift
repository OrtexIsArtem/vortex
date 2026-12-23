import Foundation

extension String {
  /// The answer's last sentence, if it asks something: only the last line counts, and it ends with "?".
  var askedSentence: String? {
    let lines = split(whereSeparator: \.isNewline)
    guard let line = lines.last(where: { !$0.allSatisfy(\.isWhitespace) }) else { return nil }
    let text = String(line).withoutMarkdown.trimmingCharacters(in: .whitespaces)
    return text.hasSuffix("?") ? text.sentences.last : nil
  }

  var firstSentence: String? { withoutMarkdown.sentences.first }

  /// What a plan calls itself, the heading it begins with; without one its first lines.
  var heading: String {
    let line = lines.first ?? ""
    return line.starts(with: /\s*#{1,6}\s/) ? String(line).withoutMarkdown : firstLines
  }

  var firstLines: String { lines.prefix(3).joined(separator: "\n").withoutMarkdown }

  /// Those with something to say.
  private var lines: [Substring] {
    split(whereSeparator: \.isNewline).filter { $0.contains { $0.isLetter || $0.isNumber } }
  }

  private var sentences: [String] {
    var sentences: [String] = []
    enumerateSubstrings(in: startIndex..., options: .bySentences) { sentence, _, _, _ in
      if let sentence { sentences.append(sentence.trimmingCharacters(in: .whitespacesAndNewlines)) }
    }
    return sentences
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

  /// Only for the eye: `so` and **so** without their marks. One alone, in a path or in a sum stays, and so does a link.
  var withoutPairsOfMarks: String {
    // What is in backticks is meant letter for letter, also `**`.
    let bold = #"(`[^`]+`)|(?<!/)\*\*(?![\s/])([^*]+)(?<![\s/])\*\*(?![\w/])"#
    let code = #"(?<!\w)`(?!\s)([^`]+)`"#
    return replacingOccurrences(of: bold, with: "$1$2", options: .regularExpression)
      .replacingOccurrences(of: code, with: "$1", options: .regularExpression)
  }
}
