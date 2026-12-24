import Foundation
import VortexCore
import VortexPlatform

/// Who speaks: what each request says of its process in the headers, in the words of Claude Code's own environment.
struct Speaker: Equatable, Sendable {
  /// 0 where Claude Code doesn't tell, before 2.1.214.
  var pid: Int32
  /// Whether a person sits there; nil where Claude Code doesn't tell.
  var isAttended: Bool?
  /// How it was started.
  var entry: String?
  /// Its program is one of the Claude app's. A script inside a chat of the app keeps the chat's `entry`, not its program.
  var isInTheClaudeApp: Bool
  /// The bundle id of the app it runs in.
  var app: String?

  init(_ headers: [String: String], program: URL?) {
    pid = headers["x-pid"].flatMap { Int32($0) } ?? 0
    isAttended = ["0": false, "1": true][headers["x-attended"] ?? ""]
    entry = headers["x-entry"]
    isInTheClaudeApp = Self.isTheClaudeApps(program)
    app = headers["x-app"]
  }

  /// The system tells where a program really lies, so links on the way to the app's folder are followed too.
  static func isTheClaudeApps(_ program: URL?) -> Bool {
    program?.resolvingSymlinksInPath().path.hasPrefix(ClaudeFinder.appFolder.resolvingSymlinksInPath().path + "/") == true
  }
}

/// What a chat of Claude Code says, read from a request and checked. All of it is only data, and anyone's: what isn't a
/// message is nil and changes nothing, and long texts are cut.
struct Message: Equatable, Sendable {
  enum Event: Equatable, Sendable {
    case hook(Hook)
    case mod(Mod)
  }

  enum Hook: Equatable, Sendable {
    case starts
    /// The person's words; or a background task's, which wakes the chat in the person's place.
    case prompt(isPersons: Bool)
    /// And when it came.
    case asks(Ask, at: Date)
    case stops(TurnEnd)
    case fails(Failure)
    /// `isOther`: the person didn't end it in the chat itself.
    case ends(isOther: Bool)
  }

  enum Mod: Equatable, Sendable {
    case wrote
    case turn
    /// And when that changed, for the word of it may come late. Where it doesn't say, a wait is taken to have begun before
    /// all that was asked, and to end after it.
    case state(isWaiting: Bool, at: Date)
    case ends(TurnEnd)
    case fails
    /// The Claude app takes long with this; nil: that is over.
    case mayAsk(AppsQuestion?)
    case measured(Measure)
    /// What became of a click.
    case answered(question: Int, isSent: Bool)
  }

  var speaker: Speaker
  var chat: Chat.ID
  /// The project's.
  var folder: String
  var name: String?
  var event: Event

  /// `time`: when it came.
  init?(_ request: HTTPRequest, from speaker: Speaker, at time: Date) {
    guard let body = try? JSONSerialization.jsonObject(with: request.body) as? [String: Any],
          let chat = Chat.id(body["session_id"] as? String),
          let folder = body["cwd"] as? String,
          let event = request.path == "/hook"
            ? Hook(body, from: speaker, at: time).map(Event.hook) : Mod(request.path, body).map(Event.mod)
    else { return nil }
    self.speaker = speaker
    self.chat = chat
    self.folder = Chat.folder(of: folder)
    name = Chat.name(body["session_title"] as? String, in: folder)
    self.event = event
  }
}

extension Chat {
  /// As it goes into a link: a UUID, and nothing that came beside it.
  static func id(_ text: String?) -> ID? {
    text.flatMap { UUID(uuidString: $0) }?.uuidString.lowercased()
  }

  /// The project's name: the folder's last part, or for a worktree of Claude Code's the folder it belongs to.
  static func folder(of path: String) -> String {
    let project = path.components(separatedBy: "/.claude/worktrees/")[0]
    return project.lastPathComponent.start(200)
  }

  /// Nil for the stand-in that Claude Code gives a chat without a name: its folder's name and two hex digits.
  static func name(_ name: String?, in folder: String) -> String? {
    guard let name, !name.isEmpty else { return nil }
    let standIn = folder.lastPathComponent + "-"
    let isStandIn = name.hasPrefix(standIn) && name.dropFirst(standIn.count).wholeMatch(of: /[0-9a-f]{2}/) != nil
    return isStandIn ? nil : name.start(200)
  }
}

extension Message.Hook {
  fileprivate init?(_ body: [String: Any], from speaker: Speaker, at time: Date) {
    switch body["hook_event_name"] as? String {
    case "SessionStart":
      self = .starts
    case "UserPromptSubmit":
      self = .prompt(isPersons: body.text("prompt")?.hasPrefix("<task-notification>") != true)
    case "PermissionRequest":
      guard let tool = body["tool_name"] as? String, let input = body["tool_input"] as? [String: Any] else { return nil }
      var ask = Ask(
        tool: tool, input: input, suggestions: body["permission_suggestions"] as? [[String: Any]] ?? [],
        // Only a program that runs Claude Code can bring such a server along, whatever another one calls itself.
        isTheApps: (body["mcp_server"] as? [String: Any])?.text("source") == "sdk", isWhole: Self.isWhole(body["tool_input"])
      )
      // A terminal shows what an agent in the background asks only once no hook waits any more.
      if speaker.entry == "cli", body["agent_id"] != nil { ask.request = nil }
      self = .asks(ask, at: time)
    case "Elicitation":
      let server = body.text("mcp_server_name", 200) ?? ""
      self = .asks(Ask(.form(server: server, message: body.text("message"), isSignIn: body.text("mode") == "url")), at: time)
    case "Stop":
      // A command or a watch that goes on isn't Claude's work.
      let tasks = body["background_tasks"] as? [[String: Any]] ?? []
      let agents = tasks.filter { !["shell", "monitor"].contains($0.text("type")) }.count
      self = .stops(TurnEnd(isAnswer: true, text: body.end(of: "last_assistant_message"), runningAgents: agents))
    // An agent's error is told as well, but its chat goes on.
    case "StopFailure" where body["agent_id"] == nil:
      self = .fails(Failure(body.text("error") ?? "", text: body.text("last_assistant_message") ?? ""))
    case "SessionEnd":
      self = .ends(isOther: body.text("reason") == "other")
    default:
      return nil
    }
  }

  /// Swift takes some keys that differ for one, as with a `K` and the sign for kelvin: its dictionary holds one of the two,
  /// and nothing would tell of the other.
  private static func isWhole(_ value: Any?) -> Bool {
    switch value {
    case let fields as NSDictionary: (fields as? [String: Any])?.count == fields.count && fields.allValues.allSatisfy(isWhole)
    case let values as NSArray: values.allSatisfy(isWhole)
    default: true
    }
  }
}

extension Message.Mod {
  fileprivate init?(_ path: String, _ body: [String: Any]) {
    switch path {
    case "/mod/wrote":
      self = .wrote
    case "/mod/turn":
      self = .turn
    case "/mod/state":
      let status = OpenChat.Status(body.text("status"), waitingFor: body.text("waitingFor"))
      let time = (body["at"] as? Double).map { Date(timeIntervalSince1970: $0 / 1000) }
      self = .state(isWaiting: status == .waiting, at: time ?? (status == .waiting ? .distantPast : .distantFuture))
    case "/mod/end":
      guard let reason = body.text("reason") else { return nil }
      var turn = TurnEnd(
        isAnswer: reason != "aborted", question: (body["question"] as? [String: Any]).flatMap(Question.init),
        recap: body.text("recap"), text: body.end(of: "text"), runningAgents: body["agents"] as? Int ?? 0,
        tasks: (body["tasks"] as? [[String: Any]] ?? []).prefix(10).compactMap { task in
          guard let number = task["number"] as? Int, let title = task.text("title", 200) else { return nil }
          return SuggestedTask(number: number, title: title, prompt: task.text("prompt") ?? "")
        },
        number: body["number"] as? Int
      )
      // Esc at a prompt ends the turn too, as an answer without a word.
      if turn.question == nil, turn.recap == nil, turn.text.isEmpty { turn.isAnswer = false }
      self = reason == "error" ? .fails : .ends(turn)
    case "/mod/slow":
      self = .mayAsk(
        body.text("site", 200).map { .site($0) } ?? body.text("folder").map { .folder(Chat.folder(of: $0)) }
          ?? body.text("task", 200).map { .task($0) }
      )
    case "/mod/measure":
      self = .measured(Measure(body))
    case "/mod/answered":
      guard let question = body["question"] as? Int else { return nil }
      self = .answered(question: question, isSent: body["isSent"] as? Bool == true)
    default:
      return nil
    }
  }
}

extension OpenChat.Status {
  /// In the words of Claude Code, which counts a menu that the person has opened as a wait of its own.
  init(_ status: String?, waitingFor: String?) {
    self = switch status {
    case "busy": .working
    case "waiting" where waitingFor != "dialog open": .waiting
    default: .idle
    }
  }
}

extension Question {
  fileprivate init?(_ body: [String: Any]) {
    guard let number = body["number"] as? Int, let title = body.text("title") else { return nil }
    let answers = (body["answers"] as? [String] ?? []).prefix(2)
    // A click answers by an answer's place among them: all or none.
    let isWhole = NotchCard.canShow(title, upTo: NotchCard.longestTitle) && answers.allSatisfy { NotchCard.canShow($0, upTo: NotchCard.longestAnswer) }
    self.init(number: number, title: title, answers: isWhole ? Array(answers) : [], isBlocking: body["isBlocking"] as? Bool == true)
  }
}

extension Measure {
  /// Of the limits only the two that Vortex shows.
  fileprivate init(_ body: [String: Any]) {
    let limits = body["rateLimits"] as? [[String: Any]] ?? []
    func limit(_ kind: String) -> Limit? { limits.first { $0.text("kind") == kind }.flatMap(Limit.init) }
    self.init(
      fiveHour: limit("five_hour"), week: limit("seven_day"),
      context: (body["context"] as? [String: Any])?.percent("percent")
    )
  }
}

extension Measure.Limit {
  fileprivate init?(_ body: [String: Any]) {
    guard let percent = body.percent("percentUsed") else { return nil }
    let time = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    self.init(percent: percent, resetsAt: body.text("resetsAt").flatMap { try? time.parse($0) })
  }
}

extension Failure {
  fileprivate init(_ error: String, text: String) {
    self = switch error {
    case "overloaded": .overloaded
    case "server_error" where text.contains("529") || text.contains("verloaded"): .overloaded
    case "authentication_failed", "oauth_org_not_allowed", "verification_required", "cloud_credential_error": .signIn
    case "billing_error", "account_on_hold": .payment
    case "rate_limit": .limit
    default: .other
    }
  }
}

extension String {
  /// Of a path that a message names, which stays a text: a URL made of it would look for it on the disk.
  var lastPathComponent: String { (self as NSString).lastPathComponent }

  /// Only so much of it. A letter's accents count too: with a million of them it is still one letter to Swift.
  func start(_ length: Int) -> String { String(unicodeScalars.prefix(length)) }
}

extension [String: Any] {
  /// A text of a message's body.
  func text(_ key: String, _ length: Int = 2000) -> String? {
    (self[key] as? String)?.start(length)
  }

  /// Rounded down, so it says 100 only once all is used.
  fileprivate func percent(_ key: String) -> Int? {
    (self[key] as? Double).map { Int(Swift.min(Swift.max($0, 0), 100)) }
  }

  /// The end of an answer: what Claude says last matters most.
  fileprivate func end(of key: String) -> String {
    String((self[key] as? String ?? "").unicodeScalars.suffix(2000))
  }
}
