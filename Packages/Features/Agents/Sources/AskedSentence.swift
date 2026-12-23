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

  /// The first three lines with something to say, and not the headings they stand under: a plan's say no more than the
  /// title of its card. Where there is nothing else, they are better than nothing.
  var firstLines: String {
    let lines = split(whereSeparator: \.isNewline).filter { $0.contains { $0.isLetter || $0.isNumber } }
    let words = lines.drop { $0.starts(with: /\s*#{1,6}\s/) }
    return (words.isEmpty ? lines[...] : words).prefix(3).joined(separator: "\n").withoutMarkdown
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
