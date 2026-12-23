import Foundation
import VortexCore

/// What a hook asks the person: all of it as the card shows it, and what goes back to Claude Code. Nothing is allowed
/// that the card didn't show, so what it can't show whole and plain only the chat can allow. A refusal is always safe.
struct Ask: Equatable, Sendable {
  private typealias Box = NotchCard.Box

  let prompt: Prompt
  /// Nil: only the chat can answer it. Its number is the book's to give.
  var request: Request?
  /// The file it is about, until its hook has said where that really lies.
  private(set) var path: String?
  /// What a question was asked with, as JSON: its answer goes back in that.
  private var input = ""

  /// A form, or a page to sign in on.
  init(_ prompt: Prompt) {
    self.prompt = prompt
  }

  /// `suggestions`: how Claude Code would allow the like of it from now on, which nobody does here. `isTheApps`: the tool is
  /// one that the Claude app brings along. `isWhole`: nothing of the input was lost on its way here.
  init(tool: String, input: [String: Any], suggestions: [[String: Any]] = [], isTheApps: Bool = false, isWhole: Bool = true) {
    prompt = Prompt(tool: tool, input: input, isTheApps: isTheApps)
    guard tool != "AskUserQuestion" else {
      guard isWhole, let questions = Self.questions(of: input) else { return }
      request = Request(number: 0, prompt: prompt, lines: [], questions: questions)
      self.input = Self.json(input)
      return
    }
    request = Request(number: 0, prompt: prompt, lines: nil, questions: [])
    let path = Self.files[tool].map { input[$0] as? String ?? "" }
    var input = input
    if Self.reasonAbove(prompt) != nil { input["description"] = nil }
    let lines = Self.lines(of: tool, input, for: prompt)
    guard isWhole, Box.canShow(lines), path.map(Self.isWhole) ?? !Self.leadsElsewhere(tool, suggestions),
          // How to go on after a plan only the chat asks.
          tool != "ExitPlanMode", Self.namesTheChat(prompt, input)
    else { return }
    self.path = path
    request?.lines = lines
    request?.isNew = tool == "Write" ? true : nil
  }

  /// Which chat a number stands for only the app's own card says, and of those that are deleted, for good, there is nothing else.
  private static func namesTheChat(_ prompt: Prompt, _ input: [String: Any]) -> Bool {
    switch prompt {
    case .app(.deleteChats): false
    case .app(.archiveChat), .app(.stopChat): input.text("session")?.contains { !$0.isWhitespace } == true
    default: true
    }
  }

  /// `found`: where the file really lies, or the nearest folder that is there, and on the next line the rest of the path;
  /// nothing if nobody knows. When that isn't what the request says, it stands at the top.
  mutating func lies(at found: String) {
    guard let path, var lines = request?.lines else { return }
    self.path = nil
    let parts = found.components(separatedBy: "\n"), place = parts.joined()
    // macOS itself keeps `/tmp` in `/private`.
    if place != path, place != "/private" + path { lines.insert(contentsOf: Box.wordForWord(place, .place), at: 0) }
    let isKnown = parts.count == 2 && !parts[0].isEmpty && Self.isWhole(place) && Box.canShow(lines)
    request?.lines = isKnown ? lines : nil
    if request?.isNew != nil { request?.isNew = isKnown ? !parts[1].isEmpty : nil }
  }

  /// What the hook prints, a line of JSON; nil: nothing that answers this request. It allows this one call as it is,
  /// never a changed one and never a rule for later.
  func answer(_ decision: Decision) -> String? {
    guard let request else { return nil }
    return switch decision {
    case .allow where request.questions.isEmpty && request.lines != nil: Self.output(["behavior": "allow"])
    case .deny where request.questions.isEmpty: Self.output(refusal)
    case let .answers(answers) where !answers.isEmpty && answers.count == request.questions.count:
      output(Array(zip(request.questions, answers)))
    default: nil
    }
  }

  /// Claude reads it word for word. Not that of a plan: it stops there, as after "Reject" in the app.
  private var refusal: [String: Any] {
    var refusal: [String: Any] = [
      "behavior": "deny", "message": "The user refused this. Don't try another way to do it; ask what they want instead.",
    ]
    if case .plan = prompt { refusal["interrupt"] = true }
    return refusal
  }

  /// Each answer goes by its question's words, as the app sends it: an option by its label, several as a list, and what he wrote
  /// himself in their place or along with them. Claude is told then to read it with care.
  private func output(_ answers: [(question: Request.Question, answer: Answer)]) -> String? {
    var said: [String: Any] = [:]
    for (question, answer) in answers {
      guard answer.options.allSatisfy(question.options.indices.contains) else { return nil }
      let words = answer.options.map { question.options[$0].title } + [answer.words].compactMap { $0 }
      guard words.count == 1 || question.takesSeveral && !words.isEmpty else { return nil }
      said[question.title] = question.takesSeveral ? words : words[0]
    }
    guard let input = try? JSONSerialization.jsonObject(with: Data(input.utf8)) as? [String: Any] else { return nil }
    return Self.output(["behavior": "allow", "updatedInput": input.merging(["answers": said]) { $1 }])
  }

  private static func output(_ decision: [String: Any]) -> String {
    json(["hookSpecificOutput": ["hookEventName": "PermissionRequest", "decision": decision]])
  }

  /// One line, compact, by its sorted keys. A number as it was written: `JSONSerialization` alone makes 19.989999999999998
  /// of 19.99.
  static func json(_ value: Any) -> String {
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

  /// One to four questions, each with two to four options, if the cards can show all of them whole: any other needs the
  /// chat's own window.
  private static func questions(of input: [String: Any]) -> [Request.Question]? {
    guard let questions = input["questions"] as? [[String: Any]], (1...4).contains(questions.count) else { return nil }
    let read = questions.compactMap(question)
    // By its words Claude Code knows which one is answered.
    return Set(read.map(\.title)).count == questions.count ? read : nil
  }

  private static func question(_ question: [String: Any]) -> Request.Question? {
    guard let text = question["question"] as? String, isPlain(text, upTo: NotchCard.longestTitle),
          let options = question["options"] as? [[String: Any]], (2...4).contains(options.count)
    else { return nil }
    let read = options.compactMap(option)
    return read.count == options.count ? .init(title: text, options: read, takesSeveral: question["multiSelect"] as? Bool == true) : nil
  }

  private static func option(_ option: [String: Any]) -> Request.Question.Option? {
    let meaning = (option["description"] as? String ?? "").withHiddenWrittenOut
    let preview = option["preview"] as? String ?? "", sample = preview.isEmpty ? [] : Box.wordForWord(preview)
    guard let label = option["label"] as? String, isPlain(label, upTo: NotchCard.longestAnswer), Box.canShow(sample),
          meaning.unicodeScalars.count <= NotchCard.longestTitle, Box.canShow(Box.wordForWord(meaning))
    else { return nil }
    return .init(title: label, text: meaning.isEmpty ? nil : meaning, sample: sample.map(\.text))
  }

  /// One line that hides nothing and is no longer than so many letters: what a click says or answers stands on the card as it
  /// is, or nothing can be clicked.
  static func isPlain(_ text: String, upTo length: Int) -> Bool {
    let lines = Box.wordForWord(text)
    return lines.map(\.text) == [text] && Box.canShow(lines) && text.unicodeScalars.count <= length && !text.allSatisfy(\.isWhitespace)
  }

  // MARK: - A permission, word for word

  /// Why a command runs, if the card can say it above the box: in a short line that hides nothing. Any other stands in the
  /// box with all the rest.
  static func reasonAbove(_ prompt: Prompt) -> String? {
    guard case let .command(_, reason?) = prompt, isPlain(reason, upTo: 100) else { return nil }
    return reason
  }

  /// What the tool works on first, then every other field of its input, known or not.
  private static func lines(of tool: String, _ input: [String: Any], for prompt: Prompt) -> [Box.Line] {
    var rest = input
    func take(_ key: String, _ kind: Box.Line.Kind = .plain) -> [Box.Line] {
      guard let text = rest[key] as? String else { return [] }
      rest[key] = nil
      return Box.wordForWord(text, kind)
    }
    var lines = switch (tool, prompt) {
    case ("Bash", .command): take("command")
    case ("Edit", .file): take("file_path") + take("old_string", .removed) + take("new_string", .added)
    case ("Write", .write): take("file_path") + take("content", .added)
    case ("NotebookEdit", .file): take("notebook_path") + take("new_source", .added)
    case (_, .page): take("url")
    case (_, .search): take("query")
    // The title says what it does.
    case (_, .app): take("path")
    default: Box.wordForWord(tool.ofServer.map { "\($0.server): \($0.tool)" } ?? tool)
    }
    // What says nothing: the line after a file's last line break, and that a change is made once.
    if tool == "Write", lines.count > 2, lines.last?.text.isEmpty == true { lines.removeLast() }
    if tool == "Edit", rest["replace_all"] as? Bool == false { rest["replace_all"] = nil }
    for (key, value) in rest.sorted(by: { $0.key < $1.key }) {
      let field = Box.wordForWord("\(key): \(value as? String ?? json(value))")
      // Set in, the next lines of a text can't pass for other fields.
      lines += field.prefix(1) + field.dropFirst().map { .init(text: "  " + $0.text) }
    }
    return lines
  }

  /// Claude Code would allow a folder from now on, one to read as a rule for `Read`, but not the command itself: then its own
  /// dialog says where that leads, as through a link, and a hook isn't told.
  private static func leadsElsewhere(_ tool: String, _ suggestions: [[String: Any]]) -> Bool {
    let rules = suggestions.flatMap { $0["rules"] as? [[String: Any]] ?? [] }.map { $0["toolName"] as? String }
    return !rules.contains(tool) && (rules.contains("Read") || suggestions.contains { $0["directories"] != nil })
  }

  /// The tools that work on one file, and what they call it.
  private static let files = ["Read": "file_path", "Edit": "file_path", "Write": "file_path", "NotebookEdit": "notebook_path"]

  /// A path from the root, in one line, that means the same to Claude Code and to the shell: no `..`, which is another folder
  /// to each of them once a link stands before it.
  private static func isWhole(_ path: String) -> Bool {
    path.utf8.count <= 1024 && path.wholeMatch(of: /(\/(?!\.\.?(\/|$))[^\/\n]+)+/.matchingSemantics(.unicodeScalar)) != nil
  }
}

extension Prompt {
  /// What a tool asks to do; its bare name when its input has another shape than Claude Code's tools have. A file's name can
  /// hide its end as well: `x⟨U+202E⟩fdp.sh` is drawn as "xhs.pdf".
  fileprivate init(tool: String, input: [String: Any], isTheApps: Bool) {
    func file(_ key: String) -> String? { input.text(key)?.lastPathComponent.withHiddenWrittenOut }
    let known: Prompt? = switch tool {
    case "Bash": input.text("command").map { .command($0, reason: input.text("description")) }
    case "Edit": file("file_path").map { .file($0) }
    case "NotebookEdit": file("notebook_path").map { .file($0) }
    case "Read": file("file_path").map { .read($0) }
    case "Write": file("file_path").map { .write($0) }
    case "WebFetch": input.text("url").map { .page($0) }
    case "WebSearch": input.text("query").map { .search($0) }
    case "Skill": input.text("skill", 200).map { .tool($0.withHiddenWrittenOut) }
    case "ExitPlanMode": input.text("plan").map { .plan($0) }
    case "AskUserQuestion":
      (input["questions"] as? [[String: Any]]).flatMap { questions in
        questions.first?.text("question").map { .question($0, count: questions.count) }
      }
    case let tool where isTheApps && Self.apps[tool] != nil: Self.apps[tool]
    case "mcp__Claude_Browser__navigate" where isTheApps, "mcp__Claude_Browser__preview_start" where isTheApps:
      input.text("url").map { .page($0) }
    // As Bash does: Keys' `run`, and any other server's tool that runs what Claude wrote.
    case let tool where tool.ofServer != nil: input.text("command").map { .command($0, reason: input.text("description")) }
    default: nil
    }
    // The Claude app calls a connector by a UUID: there the tool's own name says more.
    let name = tool.ofServer.map { UUID(uuidString: $0.server) == nil ? $0.server : $0.tool } ?? tool
    self = known ?? .tool(name.replacing(/_+/, with: " ").start(200))
  }

  private static let apps: [String: Prompt] = [
    "mcp__ccd_directory__request_directory": .app(.letIntoFolder),
    "mcp__ccd_directory__change_directory": .app(.moveChat),
    "mcp__ccd_session_mgmt__archive_session": .app(.archiveChat),
    "mcp__ccd_session_mgmt__delete_session": .app(.deleteChats),
    "mcp__ccd_session_mgmt__stop_session": .app(.stopChat),
  ]
}

extension String {
  /// Of `mcp__github__create_issue`, the name Claude Code has for another server's tool, the two that say something.
  fileprivate var ofServer: (server: String, tool: String)? {
    let parts = components(separatedBy: "__")
    return parts.count > 2 && parts[0] == "mcp" ? (parts[1], parts[2...].joined(separator: "__")) : nil
  }
}
