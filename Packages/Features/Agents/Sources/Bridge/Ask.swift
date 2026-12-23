import Foundation
import VortexCore

/// What a hook asks the person: all of it as the card shows it, and what goes back to Claude Code. Nothing is allowed
/// that the card didn't show, so what it can't show whole and plain only the chat can answer.
struct Ask: Equatable, Sendable {
  let prompt: Prompt
  /// Nil: only the chat can answer it. Its number is the book's to give.
  var request: Request?
  /// The file it is about, until its hook has said where that really lies.
  private(set) var path: String?
  /// What the hook prints for each option of a question.
  private var picks: [String] = []

  /// A form, or a page to sign in on.
  init(_ prompt: Prompt) {
    self.prompt = prompt
  }

  /// `suggestions`: how Claude Code would allow the like of it from now on, which nobody does here.
  init(tool: String, input: [String: Any], suggestions: [[String: Any]] = []) {
    prompt = Prompt(tool: tool, input: input)
    switch tool {
    case "ExitPlanMode":
      break
    case "AskUserQuestion":
      guard let options = Self.options(of: input) else { break }
      request = Request(number: 0, prompt: prompt, lines: [], options: options.map(\.option))
      picks = options.map(\.pick)
    default:
      path = Self.files[tool].map { input[$0] as? String ?? "" }
      var input = input
      if Self.reasonAbove(prompt) != nil { input["description"] = nil }
      let lines = Self.lines(of: tool, input), folders = path == nil ? Self.folders(suggestions, beside: lines) : []
      guard folders.count <= 3, Self.fit(folders + lines), path.map(Self.isWhole) != false else { break }
      request = Request(number: 0, prompt: prompt, lines: folders + lines, options: [], isNew: tool == "Write" ? true : nil)
    }
  }

  /// `found`: where the file really lies, or the nearest folder that is there, and on the next line the rest of the path;
  /// nothing if nobody knows. When that isn't what the request says, it stands at the top.
  mutating func lies(at found: String) {
    guard let path, var request else { return }
    self.path = nil
    let parts = found.components(separatedBy: "\n"), place = parts.joined()
    if !Self.isAt(place, path) { request.lines.insert(contentsOf: Self.wordForWord(place, .place), at: 0) }
    if request.isNew != nil { request.isNew = parts.last != "" }
    let isKnown = parts.count == 2 && !parts[0].isEmpty && Self.isWhole(place)
    self.request = isKnown && Self.fit(request.lines) ? request : nil
  }

  /// What the hook prints, a line of JSON; nil: nothing that answers this request. It allows this one call as it is,
  /// never a changed one and never a rule for later.
  func answer(_ decision: Decision) -> String? {
    guard let request else { return nil }
    return switch decision {
    case .allow where request.options.isEmpty: Self.output(["behavior": "allow"])
    // Claude reads it word for word.
    case .deny where request.options.isEmpty: Self.output([
        "behavior": "deny", "message": "The user refused this. Don't try another way to do it; ask what they want instead.",
      ])
    case let .option(index) where picks.indices.contains(index): picks[index]
    default: nil
    }
  }

  private static func output(_ decision: [String: Any]) -> String {
    json(["hookSpecificOutput": ["hookEventName": "PermissionRequest", "decision": decision]])
  }

  /// Compact, by its sorted keys. A number as it was written: `JSONSerialization` alone makes 19.989999999999998 of 19.99.
  private static func json(_ value: Any) -> String {
    switch value {
    case let fields as [String: Any]:
      return "{" + fields.sorted { $0.key < $1.key }.map { "\(json($0.key)):\(json($0.value))" }.joined(separator: ",") + "}"
    case let values as [Any]:
      return "[" + values.map(json).joined(separator: ",") + "]"
    case let number as NSNumber where String(cString: number.objCType) == "d" && !(number is NSDecimalNumber):
      return "\(number.doubleValue)"
    default:
      let data = try? JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed, .withoutEscapingSlashes])
      return data.map { String(decoding: $0, as: UTF8.self) } ?? "?"
    }
  }

  // MARK: - A question

  /// One question that takes one answer of two to four, without pictures of them, and that the card shows whole: any other
  /// needs the chat's own window. An answer goes back in the question's own input.
  private static func options(of input: [String: Any]) -> [(option: Request.Option, pick: String)]? {
    guard let questions = input["questions"] as? [[String: Any]], questions.count == 1,
          let text = questions[0]["question"] as? String, isPlain(text, upTo: NotchCard.longestTitle),
          questions[0]["multiSelect"] as? Bool != true,
          let options = questions[0]["options"] as? [[String: Any]], (2...4).contains(options.count)
    else { return nil }
    let read = options.compactMap { option -> (Request.Option, String)? in
      let meaning = (option["description"] as? String ?? "").withHiddenWrittenOut
      guard let label = option["label"] as? String, isPlain(label, upTo: NotchCard.longestAnswer), option["preview"] == nil,
            fit(wordForWord(meaning))
      else { return nil }
      let answered = input.merging(["answers": [text: label]]) { $1 }
      return (.init(title: label, text: meaning.isEmpty ? nil : meaning), output(["behavior": "allow", "updatedInput": answered]))
    }
    return read.count == options.count ? read : nil
  }

  /// One line that hides nothing and is no longer than so many letters: what a click says or answers stands on the card as it
  /// is, or nothing can be clicked.
  static func isPlain(_ text: String, upTo length: Int) -> Bool {
    let lines = wordForWord(text)
    return lines.map(\.text) == [text] && fit(lines) && text.unicodeScalars.count <= length && !text.allSatisfy(\.isWhitespace)
  }

  // MARK: - A permission, word for word

  /// Why a command runs, if the card can say it above the box: in a short line that hides nothing. Any other stands in the
  /// box with all the rest.
  static func reasonAbove(_ prompt: Prompt) -> String? {
    guard case let .command(_, reason?) = prompt, isPlain(reason, upTo: 100) else { return nil }
    return reason
  }

  /// What the tool works on first, then every other field of its input, known or not.
  private static func lines(of tool: String, _ input: [String: Any]) -> [NotchCard.Box.Line] {
    var rest = input
    func take(_ key: String, _ kind: NotchCard.Box.Line.Kind = .plain) -> [NotchCard.Box.Line] {
      guard let text = rest[key] as? String else { return [] }
      rest[key] = nil
      return wordForWord(text, kind)
    }
    var lines = switch tool {
    case "Bash": take("command")
    case "Edit": take("file_path") + take("old_string", .removed) + take("new_string", .added)
    case "Write": take("file_path") + take("content", .added)
    case "NotebookEdit": take("notebook_path") + take("new_source", .added)
    case "WebFetch": take("url")
    default: wordForWord(tool)
    }
    if lines.isEmpty { lines = wordForWord(tool) }
    for (key, value) in rest.sorted(by: { $0.key < $1.key }) {
      let field = wordForWord("\(key): \(value as? String ?? json(value))")
      // Set in, the next lines of a text can't pass for other fields.
      lines += field.prefix(1) + field.dropFirst().map { .init(text: "  " + $0.text) }
    }
    return lines
  }

  /// The folders that Claude Code names for it and its own words don't: a link on the way may lead there.
  private static func folders(_ suggestions: [[String: Any]], beside lines: [NotchCard.Box.Line]) -> [NotchCard.Box.Line] {
    let folders = suggestions.flatMap { suggestion in
      let rules = (suggestion["rules"] as? [[String: Any]] ?? []).compactMap { $0["ruleContent"] as? String }
      // A rule for a folder: `//Users/me/notes/**`.
      return suggestion["directories"] as? [String] ?? rules.filter { $0.hasPrefix("//") }.map {
        $0.dropFirst().replacingOccurrences(of: "/**", with: "")
      }
    }
    // Each word, and the folder it lies in.
    let words = lines.flatMap { $0.text.split { " \t\"'`=<>;|&(){},:".contains($0) } }
    let named = words.flatMap { [$0, $0[..<($0.lastIndex(of: "/") ?? $0.startIndex)]] }
    return Set(folders).filter { folder in !named.contains { isAt(folder, $0) } }.sorted().flatMap { wordForWord($0, .place) }
  }

  /// The tools that work on one file, and what they call it.
  private static let files = ["Read": "file_path", "Edit": "file_path", "Write": "file_path", "NotebookEdit": "notebook_path"]

  /// A path from the root, in one line, that means the same to Claude Code and to the shell: no `..`, which is another folder
  /// to each of them once a link stands before it.
  private static func isWhole(_ path: String) -> Bool {
    path.utf8.count <= 1024 && path.wholeMatch(of: /(\/(?!\.\.?(\/|$))[^\/\n]+)+/.matchingSemantics(.unicodeScalar)) != nil
  }

  /// macOS itself keeps `/tmp` in `/private`.
  private static func isAt(_ place: String, _ path: some StringProtocol) -> Bool { place == path || place == "/private" + path }

  private static func wordForWord(_ text: String, _ kind: NotchCard.Box.Line.Kind = .plain) -> [NotchCard.Box.Line] {
    text.withHiddenWrittenOut.split(separator: "\n", omittingEmptySubsequences: false).map { .init(text: String($0), kind: kind) }
  }

  /// No more than a person reads through, nothing that turns the order in which the letters around it are drawn, no heap of
  /// marks that covers the lines around it, and little that is put together of parts, as emoji, flags and the letters of
  /// India are: that is drawn slowly, a long line of flags for minutes.
  private static func fit(_ lines: [NotchCard.Box.Line]) -> Bool {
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

extension String {
  /// What draws nothing but a line's end or a gap would hide what is really asked: `⟨U+202E⟩`.
  fileprivate var withHiddenWrittenOut: String {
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

extension Prompt {
  /// What a tool asks to do; its bare name when its input has another shape than Claude Code's tools have. A file's name can
  /// hide its end as well: `x⟨U+202E⟩fdp.sh` is drawn as "xhs.pdf".
  fileprivate init(tool: String, input: [String: Any]) {
    func file(_ key: String) -> Prompt? { input.text(key).map { .file($0.lastPathComponent.withHiddenWrittenOut) } }
    let known: Prompt? = switch tool {
    case "Bash": input.text("command").map { .command($0, reason: input.text("description")) }
    case "Edit", "Write": file("file_path")
    case "NotebookEdit": file("notebook_path")
    case "WebFetch": input.text("url").map { .page($0) }
    case "ExitPlanMode": input.text("plan").map { .plan($0) }
    case "AskUserQuestion":
      (input["questions"] as? [[String: Any]]).flatMap { questions in
        questions.first?.text("question").map { .question($0, count: questions.count) }
      }
    default: nil
    }
    // mcp__<server>__<tool>
    let parts = tool.components(separatedBy: "__")
    self = known ?? .tool((parts.count > 2 && parts[0] == "mcp" ? parts[1] : tool).start(200))
  }
}
