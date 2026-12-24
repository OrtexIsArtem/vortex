import Foundation
import Testing
import VortexPlatform

@testable import FeatureAgents

extension ChatBook {
  /// With iTerm running, and without the number that a hook gets.
  mutating func hear(_ message: Message) -> [ChatEvent] {
    hear(message, app: message.speaker.app == ChatBookTests.iTerm.bundleID ? ChatBookTests.iTerm : nil).events
  }
}

/// Real runs of Claude Code, played from Fixtures/, next to Tests/ (in the test target, SwiftPM would want them declared
/// as resources), then the rows that no run has.
struct ChatBookTests {
  static let iTerm = AppInfo(bundleID: "com.googlecode.iterm2", name: "iTerm2")
  static let claudeApp = ClaudeFinder.appFolder.appending(path: "claude-code-fixed/a/claude.app/Contents/MacOS/claude")
  static let command = URL(fileURLWithPath: "/opt/homebrew/bin/claude")

  /// What comes of a recorded run in which the Claude app runs the processes `claudeApps`. No hook may wait on at its end.
  /// `aroundWaits`: without the states that the mod told until it kept them to itself.
  func play(_ name: String, claudeApps: Set<Int32> = [], aroundWaits: Bool = false) throws -> [ChatEvent] {
    let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "../../Fixtures/\(name).jsonl")
    var book = ChatBook()
    // `wait/3` is the hook of the third request that got a number.
    var numbers: [Int] = []
    var isWaiting = false
    let events = try String(contentsOf: file, encoding: .utf8).split(separator: "\n").flatMap { line -> [ChatEvent] in
      let record = try #require(try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])
      let path = try #require(record["path"] as? String)
      let headers = try #require(record["headers"] as? [String: String])
      let body = try JSONSerialization.data(withJSONObject: record["body"] ?? [:])
      let program = Int32(headers["x-pid"] ?? "").map { claudeApps.contains($0) ? Self.claudeApp : Self.command }
      let speaker = Speaker(headers, program: program)
      if path == "answers" { _ = book.hears(speaker, isMod: true) }
      if let wait = path.split(separator: "/").last.flatMap({ Int($0) }) { return book.hold(numbers[wait - 1]).events }
      let time = Date(timeIntervalSince1970: try #require(record["at"] as? Double))
      guard let message = Message(HTTPRequest(method: "POST", path: "/\(path)", headers: headers, body: body), from: speaker, at: time) else {
        return []
      }
      if aroundWaits, path == "mod/state" {
        let waits = (record["body"] as? [String: Any])?["status"] as? String == "waiting"
        defer { isWaiting = waits }
        guard waits || isWaiting else { return [] }
      }
      let (events, number) = book.hear(message, app: message.speaker.app == Self.iTerm.bundleID ? Self.iTerm : nil)
      numbers += number.map { [$0] } ?? []
      return events
    }
    #expect(book.held == [])
    return events
  }

  /// An answer that ends a turn, whatever its words.
  static func ended(_ question: Question? = nil, agents: Int = 0, isAnswer: Bool = true) -> ChatEvent.Kind {
    .ended(TurnEnd(isAnswer: isAnswer, question: question, text: "", runningAgents: agents))
  }

  /// The kinds without the words of the answers.
  func kinds(_ events: [ChatEvent]) -> [ChatEvent.Kind] {
    events.map { event in
      guard case var .ended(turn) = event.kind else { return event.kind }
      (turn.text, turn.recap) = ("", nil)
      return .ended(turn)
    }
  }

  /// The waits alone, in short: "waits ls" has only the way to the chat, "asks ls" can be answered.
  func waits(_ events: [ChatEvent]) -> [String] {
    func title(_ prompt: Prompt) -> String {
      switch prompt {
      case let .command(text, _), let .question(text, _): text
      default: "\(prompt)"
      }
    }
    return events.compactMap { event in
      switch event.kind {
      case let .waits(prompt, request): "\(request == nil ? "waits" : "asks") \(title(prompt))"
      case .goesOn: "goes on"
      default: nil
      }
    }
  }

  // MARK: - The recorded runs

  @Test
  func recordedTheClaudeApp() throws {
    let events = try play("app-355-team", claudeApps: [99858])
    let first = Question(number: 1, title: "Push these commits?", answers: ["Push", "Not yet"], isBlocking: false)
    let second = Question(number: 2, title: "Again?", answers: ["Yes"], isBlocking: false)
    #expect(kinds(events) == [
      .opened, .wrote, .began, Self.ended(first),
      // A click answered it.
      .began, Self.ended(),
      // Vortex came back in the middle of the first of these.
      .wrote, .began, Self.ended(), .wrote, .began, Self.ended(second), .asleep,
    ])
    #expect(events.allSatisfy { $0.chat.home == .claudeApp && $0.chat.folder == "proj" })
    // The very first word is a hook's, and the mod speaks right after it.
    #expect(events.map(\.chat.hasMod) == [false] + Array(repeating: true, count: events.count - 1))
    guard case let .ended(turn) = events[3].kind else { return }
    #expect(turn.recap == "Two commits are ready.")
    #expect(turn.text.hasPrefix("GOT(ok)"))
  }

  @Test
  func recordedAQuestionWithOptionsAndAScriptInside() throws {
    let events = try play("agents-355", claudeApps: [99936])
    #expect(kinds(events) == [
      .opened, .wrote, .began, Self.ended(), .wrote, .began, Self.ended(),
      .wrote, .began, .waits(.question("Which color?", count: 1)), .goesOn, Self.ended(),
      .wrote, .began, .waits(.command("touch a.txt", reason: "Test command")), .goesOn, Self.ended(),
      .wrote, .began, Self.ended(isAnswer: false), .asleep,
    ])
    #expect(Set(events.map(\.chat.id)).count == 1)
  }

  /// It ends its turn at once and wakes the chat when it is done; so does a command, which isn't an agent. An agent that
  /// has something to ask waits on after the turn's end.
  @Test
  func recordedAnAgentInTheBackground() throws {
    let asks = ChatEvent.Kind.waits(.command("touch sub.txt", reason: "Test command"))
    #expect(try kinds(play("bg-354", claudeApps: [1635])) == [
      .opened, .wrote, .began, Self.ended(agents: 1), .began, Self.ended(),
      .wrote, .began, Self.ended(), .began, Self.ended(),
      .wrote, .began, asks, Self.ended(agents: 1), .goesOn, .began, Self.ended(), .asleep,
    ])
  }

  /// Another server stands for the app's own, and all goes ten times faster. Only the new ones that take long: not the
  /// second look at one, a quick one, this Mac's own, "back" or a batch that opens none.
  @Test
  func recordedTheSites() throws {
    let told = try play("site-355", claudeApps: [78544]).compactMap { event -> AppsQuestion?? in
      if case let .mayAsk(question) = event.kind { .some(question) } else { nil }
    }
    #expect(told == [.site("example.com"), nil, .site("pub.dev"), nil, .site("stopped.example"), nil])
  }

  /// The mod doesn't know of its agents; the hook on the turn's end does.
  @Test
  func recordedAWorkflowInTheBackground() throws {
    #expect(try kinds(play("flow-355", claudeApps: [308])) == [
      .opened, .wrote, .began, Self.ended(agents: 1), .began, Self.ended(), .asleep,
    ])
  }

  /// He has a permission hook of his own, which allows the first of two commands at once: its request comes to Vortex only
  /// after that wait is over, and must not give the second one its title.
  @Test
  func recordedACommandThatHisOwnHookAllows() throws {
    let waits = ["one", "first", "second"].map { ChatEvent.Kind.waits(.command("touch \($0).txt", reason: "Test command")) }
    #expect(try kinds(play("own-355", claudeApps: [47588])) == [
      .opened, .wrote, .began, waits[0], .goesOn, Self.ended(),
      .wrote, .began, waits[1], .goesOn, waits[2], .goesOn, Self.ended(), .asleep,
    ])
  }

  /// Two commands in one answer are asked for one after another. An error that comes at once is told by the hook before
  /// the mod has told of the turn's beginning.
  @Test
  func recordedTwoCommandsAndEveryError() throws {
    #expect(try kinds(play("errors-355", claudeApps: [186])) == [
      .opened, .wrote, .began, Self.ended(),
      .wrote, .began, .waits(.command("touch p1.txt", reason: "Test command")), .goesOn,
      .waits(.command("touch p2.txt", reason: "Test command")), .goesOn, Self.ended(),
      .wrote, .began, .failed(.signIn), .wrote, .began, .failed(.limit), .wrote, .began, .failed(.other),
      .wrote, .began, .failed(.other), .wrote, .began, .failed(.overloaded), .asleep,
    ])
  }

  /// They come after a turn and as one moves by a point, all or only some of them, right before or after the turn's end;
  /// a used-up one before the error.
  @Test
  func recordedTheLimits() throws {
    let events = try play("measure-355", claudeApps: [78399])
    let measures = events.compactMap { if case let .measured(measure) = $0.kind { measure } else { nil } }
    let numbers = measures.map { [$0.fiveHour?.percent, $0.week?.percent] }
    let changes = numbers.reduce(into: [[Int?]]()) { if $0.last != $1 { $0.append($1) } }
    #expect(changes == [[72, 91], [73, 91], [84, nil], [90, 20], [100, nil]])
    #expect(measures.allSatisfy { $0.context == 2 })
    #expect(measures.first?.week?.resetsAt == Date(timeIntervalSince1970: 1_798_288_622))
    let last = try #require(events.lastIndex { if case .measured = $0.kind { true } else { false } })
    #expect(events[last + 1].kind == .failed(.limit))
  }

  /// Allowed, refused, refused with a stop, an option, his own words, skipped, stopped, in the app; Vortex allows, refuses,
  /// picks an option; both at once; twice he had decided before. Each can be answered here and goes as it is over.
  @Test
  func recordedEveryAnswerInTheApp() throws {
    let events = try play("asks-355", claudeApps: [85592])
    let asked = ["a", "b", "c", nil, nil, nil, "d", "e", "f", nil, "g", "h", "i"].map { $0.map { "touch \($0).txt" } ?? "Which color?" }
    #expect(waits(events) == asked.flatMap { ["asks \($0)", "goes on"] })
  }

  /// Yes, No, Esc, an option; then Vortex.
  @Test
  func recordedEveryAnswerInATerminal() throws {
    let asked = ["touch a.txt", "touch b.txt", "touch c.txt", "Which color?", "touch d.txt", "touch e.txt", "Which color?"]
    #expect(try waits(play("asks-354")) == asked.flatMap { ["asks \($0)", "goes on"] })
  }

  /// Two commands in one answer come one after another. Of two agents in the background the first stands there until both
  /// are answered, though the turn has ended long before.
  @Test
  func recordedTwoCommandsAndTwoAgents() throws {
    let events = try play("agents-ask-355", claudeApps: [86376])
    #expect(waits(events) == [
      "asks touch a1.txt", "goes on", "waits other", "waits touch a2.txt", "asks touch a2.txt", "goes on", "asks touch b1.txt", "goes on",
    ])
    let agents = kinds(events).filter { if case .measured = $0 { false } else { true } }.suffix(7)
    #expect(agents == [Self.ended(agents: 2), .began, Self.ended(agents: 1), .goesOn, .began, Self.ended(), .asleep])
  }

  /// Three times two in one answer among them, where the second one asks before the end of the first is told.
  @Test
  func recordedThirtyOneRequests() throws {
    let events = try play("order-355", claudeApps: [77768])
    let requests = events.compactMap { if case let .waits(_, request?) = $0.kind { request } else { nil } }
    #expect(requests.count == 31 && Set(requests.map(\.number)).count == 31)
    #expect(Set(requests.map { $0.lines?.map(\.text) }).count == 31)
    #expect(waits(events).filter { $0 == "goes on" }.count == 31)
  }

  /// It decides while Vortex's hook waits.
  @Test
  func aHookOfThePersonsOwnEndsTheWait() throws {
    #expect(try waits(play("other-app-allows", claudeApps: [80060])) == ["asks touch z.txt", "goes on"])
  }

  /// The mod keeps a state to itself that is no wait and ends none.
  @Test
  func theOtherStatesChangeNothing() throws {
    let runs: [(String, Set<Int32>)] = [
      ("app-355-team", [99858]), ("agents-355", [99936]), ("bg-354", [1635]), ("flow-355", [308]), ("own-355", [47588]),
      ("errors-355", [186]), ("measure-355", [78399]), ("term-354", []), ("asks-355", [85592]), ("asks-354", []),
      ("agents-ask-355", [86376]), ("order-355", [77768]), ("other-app-allows", [80060]),
    ]
    for (name, apps) in runs {
      let (all, less) = try (play(name, claudeApps: apps), play(name, claudeApps: apps, aroundWaits: true))
      #expect(kinds(all).count == kinds(less).count && waits(all) == waits(less), "\(name)")
    }
  }

  static let command1 = Prompt.command("touch a.txt && sleep 1", reason: "Test command")

  @Test
  func recordedTheNewTerminal() throws {
    let events = try play("term-354")
    #expect(kinds(events) == [
      .opened, .wrote, .began, Self.ended(),
      .wrote, .began, .waits(Self.command1), .goesOn, Self.ended(),
      .wrote, .began, .failed(.overloaded), .closed,
      .opened, .wrote, .began, Self.ended(), .closed,
    ])
    expectTwoChatsInITerm(events, untilTheClear: 13)
  }

  /// Without the mod nobody says that the command was allowed: the wait ends with the chat's next word.
  @Test
  func recordedTheOldTerminal() throws {
    let events = try play("term-220")
    #expect(kinds(events) == [
      .opened, .wrote, .began, Self.ended(),
      .wrote, .began, .waits(Self.command1), .goesOn, Self.ended(),
      .wrote, .began, .failed(.overloaded), .closed,
      .opened, .wrote, .began, Self.ended(), .closed,
    ])
    expectTwoChatsInITerm(events, untilTheClear: 13)
    #expect(events.allSatisfy { !$0.chat.hasMod })
  }

  /// `/clear` closes the chat and opens another.
  func expectTwoChatsInITerm(_ events: [ChatEvent], untilTheClear count: Int) {
    #expect(events.allSatisfy { $0.chat.home == .app(Self.iTerm) })
    #expect(Set(events.prefix(count).map(\.chat.id)).count == 1)
    #expect(Set(events.dropFirst(count).map(\.chat.id)).count == 1)
    #expect(events[0].chat.id != events[count].chat.id)
  }

  /// `claude -p` from a shell, from a chat of the app, from a terminal's chat.
  @Test(arguments: ["life-220", "life-354"])
  func recordedScriptsSayNothing(run: String) throws {
    #expect(try play(run) == [])
  }

  /// 2.1.220 tells a script inside a chat of the app nothing else than the chat itself: only its program gives it away.
  @Test
  func anOldScriptInTheAppIsKnownByItsProgram() throws {
    #expect(try kinds(play("life-220", claudeApps: [1313])) == [.opened, .wrote, .began, Self.ended(), .asleep])
  }

  // MARK: - The rows no run has

  static let id = "0a1b2c3d-0000-4000-8000-00000000000a"

  /// A hook's message; `more` is what its event brings.
  static func hook(
    _ event: String, _ more: [String: Any] = [:], id: String = id, cwd: String = "/Users/me/proj", pid: Int32 = 7,
    headers: [String: String] = ["x-entry": "cli", "x-app": "com.googlecode.iterm2"], program: URL = command, at time: TimeInterval = 0
  ) -> Message? {
    let body = more.merging(["hook_event_name": event]) { $1 }
    return message("/hook", body, id: id, cwd: cwd, pid: pid, headers: headers, program: program, at: time)
  }

  /// A request that comes at `time`, in seconds.
  static func asks(_ command: String, at time: TimeInterval) -> Message? {
    hook("PermissionRequest", ["tool_name": "Bash", "tool_input": ["command": command]], at: time)
  }

  /// The chat's state changed at `time`, whenever the word of it comes.
  static func state(_ status: String, _ waitingFor: String = "permission prompt", at time: TimeInterval) -> Message? {
    mod("state", ["status": status, "waitingFor": waitingFor, "at": time * 1000])
  }

  static func mod(_ path: String, _ more: [String: Any] = [:], id: String = id, pid: Int32 = 7, program: URL = command) -> Message? {
    let headers = ["x-attended": "1", "x-entry": program == claudeApp ? "claude-desktop" : "cli", "x-app": iTerm.bundleID]
    return message("/mod/\(path)", more, id: id, cwd: "/Users/me/proj", pid: pid, headers: headers, program: program)
  }

  static func message(
    _ path: String, _ body: [String: Any], id: String, cwd: String, pid: Int32, headers: [String: String], program: URL,
    at time: TimeInterval = 0
  ) -> Message? {
    let body = body.merging(["session_id": id, "cwd": cwd]) { $1 }
    let request = HTTPRequest(
      method: "POST", path: path, headers: [:], body: (try? JSONSerialization.data(withJSONObject: body)) ?? Data()
    )
    let speaker = Speaker(headers.merging(["x-pid": "\(pid)"]) { $1 }, program: program)
    return Message(request, from: speaker, at: Date(timeIntervalSince1970: time))
  }

  /// What comes of `messages`, one after another, in a new book.
  func hear(_ messages: Message?...) -> [ChatEvent.Kind] { hear(messages) }

  func hear(_ messages: [Message?]) -> [ChatEvent.Kind] {
    var book = ChatBook()
    return kinds(messages.flatMap { $0.map { book.hear($0) } ?? [] })
  }

  /// The mod says that it waits, a hook what for, a hundredth of a second before or after: even before the mod has said
  /// that the turn began.
  @Test
  func detailsBeforeOrAfterTheWait() {
    let turn = Self.mod("turn"), wait = Self.state("waiting", at: 1), details = Self.asks("ls", at: 1.02), onward = Self.state("busy", at: 2)
    let command = ChatEvent.Kind.waits(.command("ls", reason: nil))
    #expect(hear(turn, wait, details, onward) == [.began, .waits(.other), command, .goesOn])
    #expect(hear(turn, details, wait, onward) == [.began, command, .goesOn])
    #expect(hear(Self.mod("wrote"), details, Self.state("busy", at: 0.5), turn, wait) == [.wrote, .began, command])
    // A command that nobody had to be asked about says nothing, and nothing of it is left for the next wait.
    #expect(hear(turn, details, Self.state("waiting", at: 3)) == [.began, .waits(.other)])
    // Vortex came while it waited: a hook was the first to speak.
    #expect(hear(details, wait, onward) == [command, .goesOn])
  }

  /// The mod's words may all come late. Each says when it happened: a change of state ends only what was asked before it.
  @Test
  func theSecondOfTwoCommandsKeepsItsTitle() {
    let turn = Self.mod("turn"), first = Self.asks("ls", at: 1.02), second = Self.asks("pwd", at: 2.02)
    let waits = Self.state("waiting", at: 1), goesOn = Self.state("busy", at: 2)
    let waitsAgain = Self.state("waiting", at: 2.01), isOver = Self.state("busy", at: 3)
    let told: [ChatEvent.Kind] = [
      .began, .waits(.command("ls", reason: nil)), .goesOn, .waits(.command("pwd", reason: nil)), .goesOn,
    ]
    #expect(hear(turn, first, waits, goesOn, second, waitsAgain, isOver) == told)
    #expect(hear(turn, first, waits, second, goesOn, waitsAgain, isOver) == told)
    #expect(hear(turn, first, second, waits, goesOn, waitsAgain, isOver) == told)
  }

  /// An agent in the background still waits as the turn ends or fails, or the person writes: only the chat's state ends a wait.
  @Test
  func anAgentsRequestOutlivesTheTurn() {
    let asked = [Self.mod("turn"), Self.asks("ls", at: 1.02), Self.state("waiting", at: 1)]
    let end = Self.mod("end", ["reason": "answer", "text": "They work on.", "agents": 1])
    let failure = [Self.hook("StopFailure", ["error": "rate_limit"]), Self.mod("end", ["reason": "error"])]
    #expect(hear(asked + [end, Self.mod("wrote")] + failure + [Self.state("busy", at: 2)]) == [
      .began, .waits(.command("ls", reason: nil)), Self.ended(agents: 1), .wrote, .failed(.limit), .goesOn,
    ])
  }

  /// Rounded down, so nothing looks used up before it is. What isn't a number isn't there, and a limit whose reset can't
  /// be read has none.
  @Test
  func strangeNumbersAreCut() {
    func measure(_ limits: Any, context: Any = 0) -> Measure? {
      guard case let .measured(measure)? = hear(Self.mod("measure", ["rateLimits": limits, "context": context])).first else { return nil }
      return measure
    }
    func limit(_ percent: Any, resetsAt: Any = "2026-12-23T03:17:02.000Z") -> Measure.Limit? {
      measure([["kind": "five_hour", "percentUsed": percent, "resetsAt": resetsAt]])?.fiveHour
    }
    #expect([-5, 0.9, 72.5, 99.7, 250].map { limit($0)?.percent } == [0, 0, 72, 99, 100])
    #expect(limit(72)?.resetsAt == Date(timeIntervalSince1970: 1_797_995_822))
    #expect(limit("72") == nil)
    for reset in ["soon", 7, NSNull()] as [Any] { #expect(limit(72, resetsAt: reset) == Measure.Limit(percent: 72)) }
    for limits in ["x", [], [NSNull()], [["kind": "spend_limit", "percentUsed": 5]]] as [Any] { #expect(measure(limits) == Measure()) }
    #expect(measure([], context: ["percent": 48.9]) == Measure(context: 48))
    #expect(measure([], context: ["percent": NSNull()]) == Measure())
  }

  @Test
  func aMenuThatThePersonOpensIsNoWait() {
    let menu = Self.mod("state", ["status": "waiting", "waitingFor": "dialog open"])
    #expect(hear(menu, Self.mod("state", ["status": "idle"])) == [])
  }

  /// No UUID, which would go into a link; no JSON; an event, a path or a program nobody knows; nobody sits there.
  @Test
  func aStrangersMessageChangesNothing() {
    #expect(Self.hook("SessionStart", id: "../../etc") == nil)
    #expect(Self.hook("SessionStart", id: Self.id + "&x=1") == nil)
    // To read a UUID, macOS stops at a zero byte.
    #expect(Self.hook("SessionStart", id: Self.id.uppercased() + "\0&x=1")?.chat == Self.id)
    #expect(Self.hook("PreToolUse") == nil)
    #expect(Self.mod("rm") == nil)
    let speaker = Speaker(["x-pid": "7", "x-entry": "cli"], program: nil)
    for body in ["", "{", "[]", "{}", #"{"session_id":7,"cwd":"/"}"#, #"{"session_id":"\#(Self.id)"}"#] {
      let request = HTTPRequest(method: "POST", path: "/hook", headers: [:], body: Data(body.utf8))
      #expect(Message(request, from: speaker, at: .distantPast) == nil)
    }
    for headers in [["x-entry": "cli", "x-attended": "0"], ["x-entry": "sdk-ts", "x-attended": "1"], ["x-entry": "claude-desktop"], [:]] {
      #expect(hear(Self.hook("SessionStart", headers: headers)) == [])
    }
    // VS Code's chat once its mod has spoken: an old script inside keeps the entry.
    let start = Self.hook("SessionStart", headers: ["x-entry": "claude-vscode"])
    #expect(hear(start, Self.mod("turn"), start) == [.began, .opened])
  }

  @Test
  func everyPromptByItsTool() {
    func prompt(_ tool: String, _ input: [String: Any] = [:]) -> [ChatEvent.Kind] {
      hear(Self.hook("PermissionRequest", ["tool_name": tool, "tool_input": input]))
    }
    #expect(prompt("Bash", ["command": "git push", "description": "Send it"]) == [.waits(.command("git push", reason: "Send it"))])
    let login = "/Users/me/proj/Login.swift"
    #expect(prompt("Edit", ["file_path": login]) == [.waits(.file("Login.swift"))])
    #expect(prompt("NotebookEdit", ["notebook_path": login]) == [.waits(.file("Login.swift"))])
    #expect(prompt("Read", ["file_path": login]) == [.waits(.read("Login.swift"))])
    #expect(prompt("Write", ["file_path": login]) == [.waits(.write("Login.swift"))])
    #expect(prompt("WebFetch", ["url": "https://example.com/a"]) == [.waits(.page("https://example.com/a"))])
    #expect(prompt("WebSearch", ["query": "swift"]) == [.waits(.search("swift"))])
    #expect(prompt("Skill", ["skill": "worklog\u{200B}", "args": "May"]) == [.waits(.tool("worklog⟨U+200B⟩"))])
    #expect(prompt("AskUserQuestion", ["questions": [["question": "A?"], ["question": "B?"]]]) == [.waits(.question("A?", count: 2))])
    #expect(prompt("ExitPlanMode", ["plan": "1. Look"]) == [.waits(.plan("1. Look"))])
    #expect(prompt("mcp__github__create_issue", ["title": "x"]) == [.waits(.tool("github"))])
    #expect(prompt("mcp__Claude_Browser__computer") == [.waits(.tool("Claude Browser"))])
    // The Claude app names its connectors so: then the tool's own name says more.
    let connector = "mcp__1a59c906-04da-521d-bda7-7f71b9f9e01c__"
    #expect(prompt(connector + "search_threads") == [.waits(.tool("search threads"))])
    #expect(prompt(connector + "search__all") == [.waits(.tool("search all"))])
    // Keys' own tool, and any other server's that runs what Claude wrote, asks as Bash does.
    #expect(prompt("mcp__vortex__run", ["command": "psql {{db}}", "cwd": "/a"]) == [.waits(.command("psql {{db}}", reason: nil))])
    #expect(prompt("mcp__ssh__exec", ["command": ["ls"]]) == [.waits(.tool("ssh"))])
    #expect(prompt("Skill", ["command": "x"]) == [.waits(.tool("Skill"))])
    // Not the shape it should have: at least the tool. What isn't an input isn't shown as one.
    #expect(prompt("Bash", ["command": 7]) == [.waits(.tool("Bash"))])
    #expect(prompt("AskUserQuestion") == [.waits(.tool("AskUserQuestion"))])
    for body in [["tool_name": "Bash"], ["tool_name": "Bash", "tool_input": "ls"], ["tool_input": [:]]] as [[String: Any]] {
      #expect(Self.hook("PermissionRequest", body) == nil)
    }
    let form = ["mcp_server_name": "github", "message": "Who?", "mode": "form"]
    #expect(hear(Self.hook("Elicitation", form)) == [.waits(.form(server: "github", message: "Who?", isSignIn: false))])
    #expect(hear(Self.hook("Elicitation", form.merging(["mode": "url"]) { $1 })) == [
      .waits(.form(server: "github", message: "Who?", isSignIn: true)),
    ])
  }

  @Test
  func everyFailureByItsName() {
    func failure(_ error: String, _ text: String = "API Error") -> [ChatEvent.Kind] {
      hear(Self.hook("StopFailure", ["error": error, "last_assistant_message": text]))
    }
    #expect(failure("overloaded") == [.failed(.overloaded)])
    #expect(failure("server_error", "API Error: Repeated 529 errors") == [.failed(.overloaded)])
    #expect(failure("server_error", "Overloaded") == [.failed(.overloaded)])
    #expect(failure("server_error", "500") == [.failed(.other)])
    for error in ["authentication_failed", "oauth_org_not_allowed", "verification_required", "cloud_credential_error"] {
      #expect(failure(error) == [.failed(.signIn)])
    }
    for error in ["billing_error", "account_on_hold"] { #expect(failure(error) == [.failed(.payment)]) }
    #expect(failure("rate_limit") == [.failed(.limit)])
    for error in ["unknown", "invalid_request", "something_new"] { #expect(failure(error) == [.failed(.other)]) }
  }

  /// Claude hears of it and goes on.
  @Test
  func anAgentsErrorIsNotItsChats() {
    #expect(hear(Self.hook("StopFailure", ["error": "server_error", "agent_id": "a8347832eda0843b4"])) == [])
  }

  /// So Claude Code ends a turn whose prompt the person refuses with Esc.
  @Test
  func anAnswerWithoutAWordIsAStop() {
    #expect(hear(Self.mod("end", ["reason": "answer", "text": ""])) == [Self.ended(isAnswer: false)])
    #expect(hear(Self.mod("end", ["reason": "answer", "text": "", "recap": "Two commits."])) == [Self.ended()])
  }

  /// With the mod an error is told once, after the turn's beginning, whichever of the two speaks first.
  @Test
  func anErrorEndsItsOwnTurn() {
    let hook = Self.hook("StopFailure", ["error": "rate_limit"])
    let turn = Self.mod("turn"), end = Self.mod("end", ["reason": "error"])
    #expect(hear(Self.mod("wrote"), hook, turn, end, turn) == [.wrote, .began, .failed(.limit), .began])
    #expect(hear(turn, end, hook, turn, hook, end) == [.began, .failed(.limit), .began, .failed(.limit)])
  }

  /// The mod doesn't know of a workflow's agents; without the hook's word before its own they aren't waited for.
  @Test
  func agentsThatOnlyTheHookKnows() {
    let stop = Self.hook("Stop", ["background_tasks": [["type": "workflow"], ["type": "subagent"], ["type": "shell"]]])
    let end = Self.mod("end", ["reason": "answer", "text": "They work on.", "agents": 1])
    #expect(hear(Self.mod("turn"), stop, end, Self.mod("turn"), end) == [
      .began, Self.ended(agents: 2), .began, Self.ended(agents: 1),
    ])
  }

  @Test
  func aFolderInsideAWorktree() {
    #expect(Self.hook("SessionStart", cwd: "/Users/me/vortex/.claude/worktrees/x")?.folder == "vortex")
    #expect(Self.hook("SessionStart", cwd: "/Users/me/vortex/.claude/worktrees/x/Packages")?.folder == "vortex")
    #expect(Self.hook("SessionStart", cwd: "/Users/me/my proj/")?.folder == "my proj")
    // A text, never looked for on the disk: that would find the folder Vortex runs in.
    #expect(Self.hook("SessionStart", cwd: "")?.folder == "")
  }

  @Test
  func theStandInNameIsNoName() {
    #expect(Chat.name("proj-e4", in: "/Users/me/proj") == nil)
    #expect(Chat.name("x-e4", in: "/Users/me/vortex/.claude/worktrees/x") == nil)
    #expect(Chat.name("", in: "/Users/me/proj") == nil)
    #expect(Chat.name("proj-e4x", in: "/Users/me/proj") == "proj-e4x")
    #expect(Chat.name("Fix the login", in: "/Users/me/proj") == "Fix the login")
    var book = ChatBook()
    let start = Self.hook("SessionStart", ["session_title": "Fix the login"])
    #expect(start.map { book.hear($0) }?.first?.chat.name == "Fix the login")
    // With the mod a prompt says nothing but a new name.
    _ = Self.mod("turn").map { book.hear($0) }
    let renamed = Self.hook("UserPromptSubmit", ["prompt": "go", "session_title": "Login"]).map { book.hear($0) }
    #expect(renamed?.map(\.kind) == [.named] && renamed?.first?.chat.name == "Login")
    #expect(Self.hook("UserPromptSubmit", ["prompt": "go", "session_title": "Login"]).map { book.hear($0) } == [])
    // The list of open chats tells the names Claude Code found by itself.
    #expect(book.name(Self.id, "Sign in").map(\.chat.name) == ["Sign in"])
    #expect(book.name(Self.id, "Sign in") == [])
    #expect(book.name("a stranger", "Sign in") == [])
  }

  @Test
  func fiftyChatsAtMost() {
    var book = ChatBook()
    func start(_ number: Int) -> [String] {
      let id = String(format: "0a1b2c3d-0000-4000-8000-%012d", number)
      let events = Self.hook("SessionStart", id: id, pid: Int32(number)).map { book.hear($0) } ?? []
      return events.map { "\($0.kind) \($0.chat.id.suffix(2))" }
    }
    for number in 1...50 { #expect(start(number) == [String(format: "opened %02d", number)]) }
    _ = start(1)
    #expect(start(51) == ["closed 02", "opened 51"])
    // One that is over gives way first.
    _ = Self.hook("SessionEnd", ["reason": "other"], id: "0a1b2c3d-0000-4000-8000-000000000040", pid: 40).map { book.hear($0) }
    #expect(start(52) == ["closed 40", "opened 52"])
  }

  /// `kill -9` and a crash say nothing: the process itself tells. The app's own chats come back; what it still says
  /// after its end comes too late.
  @Test
  func aKilledProcessIsAsleepInTheAppAndClosedElsewhere() {
    let app = ["x-entry": "claude-desktop"]
    var book = ChatBook()
    _ = Self.hook("SessionStart", pid: 7, headers: app, program: Self.claudeApp).map { book.hear($0) }
    _ = Self.hook("SessionStart", id: "0a1b2c3d-0000-4000-8000-00000000000b", pid: 8).map { book.hear($0) }
    let words = book.words
    #expect(book.processEnded(7).map(\.kind) == [.asleep])
    // Its end is news as well, for a list from before it.
    #expect(book.hasSpoken(Self.id, since: words) && !book.hasSpoken(Self.id, since: book.words))
    #expect(book.processEnded(7) == [])
    #expect(book.processEnded(8).map(\.kind) == [.closed])
    #expect(Self.mod("end", ["reason": "answer"], pid: 7, program: Self.claudeApp).map { book.hear($0) } == [])
    // Written to again, it is back in a new process.
    #expect(Self.hook("SessionStart", pid: 9, headers: app, program: Self.claudeApp).map { book.hear($0) }?.map(\.kind) == [.opened])
    #expect(Self.mod("turn", pid: 9, program: Self.claudeApp).map { book.hear($0) }?.map(\.kind) == [.began])
  }

  @Test
  func withoutTheModTheAppsChatIsHeardByItsProgram() {
    let app = ["x-entry": "claude-desktop", "x-app": "com.anthropic.claudefordesktop"]
    let prompt: [String: Any] = ["prompt": "hello"]
    var book = ChatBook()
    let events = Self.hook("UserPromptSubmit", prompt, headers: app, program: Self.claudeApp).map { book.hear($0) }
    #expect(events?.map(\.kind) == [.wrote, .began])
    #expect(events?.first?.chat == Chat(id: Self.id, folder: "proj", home: .claudeApp, hasMod: false))
    // A background task that ended speaks in the person's place.
    let task: [String: Any] = ["prompt": "<task-notification>\n<task-id>1</task-id>"]
    #expect(Self.hook("UserPromptSubmit", task, headers: app, program: Self.claudeApp).map { book.hear($0) }?.map(\.kind) == [.began])
    let tasks = ["shell", "monitor", "subagent", "workflow"].map { ["type": $0] }
    let stop = Self.hook("Stop", ["last_assistant_message": "Done.", "background_tasks": tasks], headers: app, program: Self.claudeApp)
    #expect(stop.map { book.hear($0) }?.map(\.kind) == [.ended(TurnEnd(isAnswer: true, text: "Done.", runningAgents: 2))])
  }

  /// Only so much of anyone's words: the end of an answer, the start of all else.
  @Test
  func longTextsAreCut() {
    let long = "a" + String(repeating: "x", count: 5000) + "z"
    let end = TurnEnd(isAnswer: true, text: String(long.suffix(2000)), runningAgents: 0)
    #expect(Self.hook("Stop", ["last_assistant_message": long])?.event == .hook(.stops(end)))
    #expect(Self.mod("end", ["reason": "answer", "text": long])?.event == .mod(.ends(end)))
    #expect(hear(Self.hook("PermissionRequest", ["tool_name": "Bash", "tool_input": ["command": long]])) == [
      .waits(.command(String(long.prefix(2000)), reason: nil)),
    ])
    #expect(Self.hook("SessionStart", ["session_title": long])?.name?.count == 200)
    // One letter with a million accents is one letter only to Swift.
    let accents = "a" + String(repeating: "\u{301}", count: 5000)
    let accented = Self.mod("end", ["reason": "answer", "text": accents, "recap": accents, "question": ["number": 1, "title": accents, "answers": [accents]]])
    guard case let .mod(.ends(turn))? = accented?.event else {
      Issue.record("Not heard")
      return
    }
    #expect([turn.text, turn.recap, turn.question?.title].map { $0?.unicodeScalars.count } == [2000, 2000, 2000] && turn.question?.answers == [])
    #expect(Self.hook("SessionStart", ["session_title": accents], cwd: "/" + accents).map { [$0.name, $0.folder].map { $0?.unicodeScalars.count } } == [200, 200])
    let many: [String: Any] = ["number": 1, "title": "Which?", "answers": Array(repeating: "Yes", count: 90), "isBlocking": true]
    #expect(hear(Self.mod("end", ["reason": "answer", "question": many])) == [
      Self.ended(Question(number: 1, title: "Which?", answers: ["Yes", "Yes"], isBlocking: true)),
    ])
  }
}
