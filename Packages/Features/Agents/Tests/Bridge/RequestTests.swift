import Foundation
import Testing
import VortexPlatform

@testable import FeatureAgents

/// A request that the person can answer here, from its number to the end of its hook's wait.
struct RequestTests {
  static let other = "0a1b2c3d-0000-4000-8000-00000000000b"
  static let app = ["x-entry": "claude-desktop"]

  /// A book in which the mods of processes 7 and 8 have spoken.
  static func book() -> ChatBook {
    var book = ChatBook()
    for (chat, pid) in [(ChatBookTests.id, 7), (other, 8)] as [(String, Int32)] {
      _ = ChatBookTests.mod("turn", id: chat, pid: pid).map { book.hear($0) }
    }
    return book
  }

  /// A command's request, and the number its hook gets.
  static func ask(
    _ book: inout ChatBook, _ command: String = "ls", chat: String = ChatBookTests.id, pid: Int32 = 7, at time: TimeInterval = 1.02,
    more: [String: Any] = [:], headers: [String: String] = ["x-entry": "cli"], program: URL = ChatBookTests.command
  ) -> (events: [ChatEvent], number: Int?) {
    let body = more.merging(["tool_name": "Bash", "tool_input": ["command": command]]) { more, _ in more }
    let message = ChatBookTests.hook("PermissionRequest", body, id: chat, pid: pid, headers: headers, program: program, at: time)
    return message.map { book.hear($0, running: []) } ?? ([], nil)
  }

  static func state(_ status: String, at time: TimeInterval, chat: String = ChatBookTests.id, pid: Int32 = 7) -> Message? {
    ChatBookTests.mod("state", ["status": status, "at": time * 1000], id: chat, pid: pid)
  }

  // MARK: - Who gets a number

  @Test
  func theButtonsComeOnceTheHookWaits() throws {
    var book = Self.book()
    let (events, number) = Self.ask(&book, "git push")
    #expect(events == [] && book.held == [])
    #expect(Self.state("waiting", at: 1).map { book.hear($0) }?.map(\.kind) == [.waits(.command("git push", reason: nil))])
    let (isHeld, then) = try book.hold(#require(number))
    guard case let .waits(_, request?)? = then.first?.kind else {
      Issue.record("\(then)")
      return
    }
    #expect(isHeld && then.count == 1 && book.held == [number])
    #expect(request.number == number && request.lines?.map(\.text) == ["git push"])
  }

  /// A form, a question that the card can't show, a chat without the mod, which couldn't say that the wait is over.
  @Test
  func whatOnlyTheChatCanAnswerGetsNoNumber() {
    var book = Self.book()
    let form = ChatBookTests.hook("Elicitation", ["mcp_server_name": "github"])
    #expect(form.map { book.hear($0, running: []).number } == .some(nil))
    #expect(Self.ask(&book, more: ["tool_name": "AskUserQuestion", "tool_input": ["questions": []]]).number == nil)
    #expect(Self.ask(&book, pid: 9).number == nil)
    #expect(Self.ask(&book).number != nil)
  }

  /// A plan, and a command that leads elsewhere.
  @Test
  func whatCantBeAllowedHasANumberToo() throws {
    let plan: [String: Any] = ["tool_name": "ExitPlanMode", "tool_input": ["plan": "1. Look"]]
    for more in [plan, ["permission_suggestions": [["directories": ["/c"]]]]] {
      var book = Self.book()
      let number = try #require(Self.ask(&book, more: more).number)
      _ = (book.hold(number), Self.state("waiting", at: 1).map { book.hear($0) })
      #expect(book.decide(number, .allow) == nil && book.held == [number])
      #expect(book.decide(number, .deny)?.answer.contains(#""behavior":"deny""#) == true && book.held == [])
    }
  }

  /// It would run into a person's silence: without us it is over at once.
  @Test
  func aScriptGetsNoNumber() {
    var book = Self.book()
    #expect(Self.ask(&book, headers: ["x-entry": "cli", "x-attended": "0"]).number == nil)
    #expect(Self.ask(&book, headers: ["x-entry": "sdk-cli"]).number == nil)
    // Inside a chat of the app only its program gives it away.
    #expect(Self.ask(&book, headers: Self.app).number == nil)
  }

  /// Its dialog doesn't show there for as long as a hook waits.
  @Test
  func aTerminalsAgentGetsNoNumber() {
    var book = Self.book()
    let agent = ["agent_id": "a8347832eda0843b4"]
    #expect(Self.ask(&book, more: agent).number == nil)
    #expect(Self.state("waiting", at: 1).map { book.hear($0) }?.map(\.kind) == [.waits(.command("ls", reason: nil))])
    #expect(Self.ask(&book, more: agent, headers: Self.app, program: ChatBookTests.claudeApp).number != nil)
  }

  /// A hook from before Vortex was started anew mustn't get the answer to another request.
  @Test
  func aNumberIsNeverGivenAgain() {
    let numbers = (0..<50).flatMap { _ in
      var book = Self.book()
      return (0..<50).compactMap { _ in Self.ask(&book).number }
    }
    #expect(numbers.count == 2500 && Set(numbers).count == 2500)
    #expect(numbers.allSatisfy { $0 > 0 })
  }

  /// The hook looks where the file lies while it waits, and either word may come first. Until both are there the card has only
  /// the way to the chat.
  @Test(arguments: [false, true])
  func aFilesButtonsComeOnceItWasLookedAt(isLookFirst: Bool) throws {
    var book = Self.book()
    func ask() throws -> Int {
      try #require(Self.ask(&book, more: ["tool_name": "Write", "tool_input": ["file_path": "/a/b", "content": "x"]]).number)
    }
    let number = try ask()
    #expect(Self.state("waiting", at: 1).map { book.hear($0) }?.map(\.kind) == [.waits(.write("b"))])
    let steps = [{ book.hold(number).events }, { book.lies(number, at: "/c\n/b") }]
    #expect((isLookFirst ? steps[1] : steps[0])() == [])
    guard case let .waits(_, request?)? = (isLookFirst ? steps[0] : steps[1])().first?.kind else {
      Issue.record("Not asked")
      return
    }
    #expect(request.number == number && request.lines?.first == .init(text: "/c/b", kind: .place))
    // Another word is none.
    #expect(book.lies(number, at: "/a\n/b") == [] && book.lies(number &+ 1, at: "/a\n/b") == [])
    #expect(book.decide(number, .allow) != nil)
  }

  /// Then it can only be refused.
  @Test
  func aFileThatNobodyFoundCantBeAllowed() throws {
    var book = Self.book()
    let number = try #require(Self.ask(&book, more: ["tool_name": "Edit", "tool_input": ["file_path": "/a/b"]]).number)
    _ = (book.hold(number), Self.state("waiting", at: 1).map { book.hear($0) })
    #expect(book.held == [number] && book.decide(number, .allow) == nil)
    #expect(book.lies(number, at: "").map(\.kind) == [.waits(Request(number: number, prompt: .file("b"), lines: nil, questions: []))])
    #expect(book.decide(number, .allow) == nil && book.decide(number, .deny) != nil)
  }

  // MARK: - Which of them it waits for

  enum Step: Equatable {
    case asks(String), holds(String), begins(TimeInterval), ends(TimeInterval)
  }

  /// Every way in which two rows of steps can come, each row in its own order.
  static func merges(_ one: [Step], _ other: [Step]) -> [[Step]] {
    guard let first = one.first, let second = other.first else { return [one + other] }
    return merges(Array(one.dropFirst()), other).map { [first] + $0 } + merges(one, Array(other.dropFirst())).map { [second] + $0 }
  }

  /// The hooks' words and the mod's are two rows, and either may be late. Whatever comes first, each command is asked once,
  /// and at the end no hook waits. When the person answers the first one here, the word that this wait is over may come after
  /// the second request, which then goes and comes again.
  @Test(arguments: [false, true])
  func anyOrderIsTheSame(isAnsweredHere: Bool) {
    let hooks: [Step] = [.asks("one"), .holds("one"), .asks("two"), .holds("two")]
    let mod: [Step] = [.begins(1), .ends(2), .begins(2.01), .ends(3)]
    let times = ["one": 1.02, "two": 2.02]
    func isBefore(_ one: Step, _ other: Step, in order: [Step]) -> Bool { order.firstIndex(of: one)! < order.firstIndex(of: other)! }
    let orders = Self.merges(hooks, mod).filter {
      // A wait ends only once its hook waits and, when the answer comes from here, once it was told.
      isBefore(.holds("one"), .ends(2), in: $0) && isBefore(.holds("two"), .ends(3), in: $0)
        && (!isAnsweredHere || isBefore(.begins(1), .asks("two"), in: $0))
    }
    #expect(orders.count > 10)
    for order in orders + [[.asks("one"), .holds("one"), .begins(1), .ends(2)], [.begins(1), .asks("one"), .holds("one"), .ends(2)]] {
      var book = Self.book()
      var numbers: [String: Int] = [:]
      var all: [ChatEvent] = []
      for step in order {
        var events: [ChatEvent]
        switch step {
        case let .asks(command): (events, numbers[command]) = Self.ask(&book, command, at: times[command]!)
        case let .holds(command): events = book.hold(numbers[command]!).events
        case let .begins(time): events = Self.state("waiting", at: time).map { book.hear($0) } ?? []
        case let .ends(time): events = Self.state("busy", at: time).map { book.hear($0) } ?? []
        }
        if isAnsweredHere, case let .waits(_, request?)? = events.last?.kind, request.number == numbers["one"] {
          let decided = book.decide(request.number, .allow)
          #expect(decided?.answer.contains("allow") == true)
          events += decided?.events ?? []
        }
        all += events
      }
      let waits = ChatBookTests().waits(all)
      var asks = ["asks one"]
      if order.contains(.asks("two")) {
        asks += isAnsweredHere && isBefore(.holds("two"), .ends(2), in: order) ? ["asks two", "asks two"] : ["asks two"]
      }
      #expect(waits.filter { $0.hasPrefix("asks") } == asks, "\(order): \(waits)")
      #expect(waits.last == "goes on" && book.held == [], "\(order): \(waits)")
    }
  }

  /// Two agents ask side by side: the next one comes with the answer to the first, as nothing else tells of that.
  @Test
  func theNextOneComesWithTheAnswer() throws {
    var book = Self.book()
    let one = try #require(Self.ask(&book, "one").number), two = try #require(Self.ask(&book, "two", at: 1.03).number)
    #expect(book.hold(two).events == [] && book.hold(one).events == [])
    let waits = ChatBookTests().waits
    #expect(waits(Self.state("waiting", at: 1).map { book.hear($0) } ?? []) == ["asks one"])
    #expect(waits(book.decide(one, .deny)?.events ?? []) == ["asks two"])
    #expect(book.held == [two] && book.decide(one, .allow) == nil)
    #expect(waits(book.decide(two, .allow)?.events ?? []) == [])
    #expect(waits(Self.state("busy", at: 5).map { book.hear($0) } ?? []) == ["goes on"])
  }

  /// His own hook allows a command at once: its request comes after its own end. The next wait lets it go.
  @Test
  func whatAnotherHookDecidedIsForgotten() throws {
    var book = Self.book()
    _ = [Self.state("waiting", at: 1), Self.state("busy", at: 1.01)].map { $0.map { book.hear($0) } }
    let number = try #require(Self.ask(&book).number)
    #expect(book.hold(number) == (true, []))
    // No card shows it, so no click can mean it.
    #expect(book.decide(number, .allow) == nil)
    #expect(ChatBookTests().waits(Self.state("waiting", at: 5).map { book.hear($0) } ?? []) == ["waits other"])
    #expect(book.held == [])
  }

  /// A chat that is still open with the plugin as it was: the end of a wait ends all that was asked, its beginning nothing.
  @Test
  func withoutATimeItIsAsToday() throws {
    var book = Self.book()
    func state(_ status: String) -> [ChatEvent.Kind]? { ChatBookTests.mod("state", ["status": status]).map { book.hear($0) }?.map(\.kind) }
    _ = [Self.ask(&book, "one"), Self.ask(&book, "two", at: 9)]
    #expect(state("waiting") == [.waits(.command("one", reason: nil))])
    #expect(state("busy") == [.goesOn])
    #expect(state("waiting") == [.waits(.other)])
  }

  /// The word of its hook may come a moment before the wait begins, never more: what came before that waited for another word.
  @Test(arguments: [(1.06, true), (1.08, false)])
  func aRequestMayComeAMomentBeforeItsWait(began: TimeInterval, isItsOwn: Bool) throws {
    var book = Self.book()
    let number = try #require(Self.ask(&book, at: 1.02).number)
    _ = (book.hold(number), Self.state("waiting", at: began).map { book.hear($0) })
    #expect((book.decide(number, .allow) != nil) == isItsOwn)
  }

  // MARK: - A chat that doesn't say that it waits

  /// In plan and auto mode Claude Code may run its hooks to their end before it asks, and ours has none but the click.
  @Test
  func aHookWhoseChatDoesNotWaitIsLetGo() throws {
    var book = Self.book()
    let number = try #require(Self.ask(&book, "git push").number)
    #expect(book.hold(number).isHeld)
    book.letGo(number, at: Date(timeIntervalSince1970: 3))
    #expect(book.held == [] && book.decide(number, .allow) == nil)
    // Now it asks: the person is told what, and the chat answers.
    func hear(_ status: String, at time: TimeInterval) -> [ChatEvent.Kind]? { Self.state(status, at: time).map { book.hear($0) }?.map(\.kind) }
    #expect(hear("waiting", at: 3.3) == [.waits(.command("git push", reason: nil))])
    #expect(hear("busy", at: 9) == [.goesOn])
    #expect(hear("waiting", at: 10) == [.waits(.other)])
  }

  /// His own hook decided it after all, and nothing was asked: the next wait is about something else.
  @Test
  func whatWasLetGoAndNeverAskedIsForgotten() throws {
    var book = Self.book()
    let number = try #require(Self.ask(&book, "one").number)
    _ = book.hold(number)
    book.letGo(number, at: Date(timeIntervalSince1970: 3))
    let next = try #require(Self.ask(&book, "two", at: 5.02).number)
    _ = book.hold(next)
    #expect(ChatBookTests().waits(Self.state("waiting", at: 5).map { book.hear($0) } ?? []) == ["asks two"])
  }

  @Test
  func aHookWhoseChatWaitsIsHeldOn() throws {
    var book = Self.book()
    let one = try #require(Self.ask(&book, "one").number), two = try #require(Self.ask(&book, "two", at: 1.03).number)
    for number in [one, two] { _ = book.hold(number) }
    _ = Self.state("waiting", at: 1).map { book.hear($0) }
    for number in [one, two] { book.letGo(number, at: Date(timeIntervalSince1970: 3)) }
    #expect(book.held == [one, two] && book.decide(one, .allow) != nil && book.decide(two, .allow) != nil)
  }

  /// The next request came with the answer to the last, before the chat's word that it goes on: it waits only once the chat
  /// says so.
  @Test
  func theNextOneIsLetGoToo() throws {
    var book = Self.book()
    let one = try #require(Self.ask(&book, "one").number)
    _ = (book.hold(one), Self.state("waiting", at: 1).map { book.hear($0) }, book.decide(one, .allow))
    let two = try #require(Self.ask(&book, "two", at: 5.02).number)
    _ = book.hold(two)
    #expect(ChatBookTests().waits(Self.state("busy", at: 5).map { book.hear($0) } ?? []) == ["goes on"])
    #expect(book.held == [two])
    book.letGo(two, at: Date(timeIntervalSince1970: 7))
    #expect(book.held == [])
  }

  // MARK: - Every way it leaves

  /// Whatever takes a request away lets its hook go, and its number is worth nothing from then on.
  @Test(arguments: ["answered", "goes on", "chat ends", "chat sleeps", "process ends", "another process", "twenty more", "fifty chats more"])
  func everyWayOutLetsTheHookGo(way: String) throws {
    var book = Self.book()
    let number = try #require(Self.ask(&book).number)
    #expect(book.hold(number).isHeld)
    _ = Self.state("waiting", at: 1).map { book.hear($0) }
    #expect(book.held == [number])
    func hear(_ message: Message?) { _ = message.map { book.hear($0) } }
    switch way {
    case "answered": #expect(book.decide(number, .allow) != nil)
    case "goes on": hear(Self.state("busy", at: 2))
    case "chat ends": hear(ChatBookTests.hook("SessionEnd", ["reason": "clear"]))
    case "chat sleeps": hear(ChatBookTests.hook("SessionEnd", ["reason": "other"], headers: Self.app, program: ChatBookTests.claudeApp))
    case "process ends": _ = book.processEnded(7)
    case "another process": hear(ChatBookTests.mod("turn", pid: 9))
    case "twenty more": for _ in 0..<20 { _ = Self.ask(&book) }
    default:
      for index in 0..<50 { hear(ChatBookTests.hook("SessionStart", id: String(format: "0a1b2c3d-0000-4000-8000-%012d", index), pid: Int32(100 + index))) }
    }
    #expect(book.held == [])
    #expect(book.decide(number, .allow) == nil && !book.hold(number).isHeld)
  }

  /// Nobody but its first hook may wait for it, and an answer it doesn't have changes nothing.
  @Test
  func aNumberIsForOneHookAndOneAnswer() throws {
    var book = Self.book()
    let number = try #require(Self.ask(&book).number)
    _ = Self.state("waiting", at: 1).map { book.hear($0) }
    // Its card has no buttons yet.
    #expect(book.decide(number, .allow) == nil)
    #expect(book.hold(number).isHeld && !book.hold(number).isHeld)
    #expect(!book.hold(number &+ 1).isHeld && !book.hold(0).isHeld)
    #expect(book.decide(number, .answers([Answer(options: [0])])) == nil && book.held == [number])
    #expect(book.decide(number, .deny) != nil && book.decide(number, .deny) == nil)
  }

  /// A process lives on after `/clear`: nothing more is said to the chat that was in it.
  @Test
  func aClosedChatIsServedNoMore() {
    var book = Self.book()
    #expect(book.chat(ChatBookTests.id)?.pid == 7)
    _ = ChatBookTests.hook("SessionEnd", ["reason": "clear"]).map { book.hear($0) }
    #expect(book.chat(ChatBookTests.id) == nil && book.chat(Self.other)?.pid == 8)
    #expect(Self.ask(&book).number == nil)
  }
}
