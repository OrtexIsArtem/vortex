import ComposableArchitecture
import Foundation
import Testing
import VortexPlatform

@testable import FeatureAgents

/// The live bridge with a stand-in for the socket file: the tests say what Claude Code's processes say.
@Suite(.timeLimit(.minutes(10)))
struct LiveBridgeTests {
  static let a = "0a1b2c3d-0000-4000-8000-00000000000a"
  static let b = "0a1b2c3d-0000-4000-8000-00000000000b"
  static let vortexBegan = Date(timeIntervalSince1970: 1000)

  let socket = AsyncStream.makeStream(of: LocalCall.self)
  /// Process 7 lives until this ends, and who waits for that wakes for nothing else.
  let seven = AsyncStream.makeStream(of: Never.self)
  let runs = LockIsolated<[ClaudeCommand]>([])

  /// `lists` is what `claude` says of the chats, `plugins` of the plugins; `meanwhile` happens while it runs a command;
  /// `sockets` are listened at one after another.
  func makeBridge(
    lists chats: String? = nil, plugins: String? = nil, meanwhile: @escaping @Sendable (ClaudeCommand) async -> Void = { _ in },
    clock: any Clock<Duration> = TestClock(), sockets: (@Sendable () throws -> AsyncStream<LocalCall>)? = nil
  ) -> LiveBridge {
    withDependencies {
      $0.localSocketClient.calls = { [socket] _ in try sockets?() ?? socket.stream }
      $0.appsClient.app = { _ in nil }
      // Process 2 runs in a terminal.
      $0.appsClient.hosting = { $0 == 2 ? ChatBookTests.iTerm : nil }
      $0.claudeCodeClient.copies = { [URL(fileURLWithPath: "/opt/homebrew/bin/claude")] }
      $0.claudeCodeClient.run = { [runs] _, command in
        runs.withValue { $0.append(command) }
        await meanwhile(command)
        let answer = command == .version ? "2.1.355 (Claude Code)" : command == .chats ? chats : plugins
        return answer.map { .init(exitCode: 0, stdout: Data($0.utf8)) }
      }
      // Process 9 is one of the Claude app's.
      $0.claudeCodeClient.program = { $0 == 9 ? ChatBookTests.claudeApp : ChatBookTests.command }
      $0.claudeCodeClient.ended = { [seven] pid in
        if pid == 7 { await Task { for await _ in seven.stream {} }.value } else { for await _ in AsyncStream<Never>.never {} }
      }
      $0.continuousClock = AnyClock(clock)
      $0.date = .constant(Self.vortexBegan)
    } operation: {
      LiveBridge(LiveConnection(folder: LiveConnectionTests.folder))
    }
  }

  /// A process says something of its chat; returns what Vortex answers.
  @discardableResult
  func say(
    _ path: String, _ more: [String: Any] = [:], text: String? = nil, chat: String = a, pid: Int32 = 1, isAttended: Bool = true
  ) async -> String {
    let body = more.merging(["session_id": chat, "cwd": "/Users/me/proj"]) { $1 }
    let request = HTTPRequest(
      method: "POST", path: path, headers: ["x-pid": "\(pid)", "x-entry": "cli", "x-attended": isAttended ? "1" : "0"],
      body: text.map { Data($0.utf8) } ?? (try? JSONSerialization.data(withJSONObject: body)) ?? Data()
    )
    let (answers, answer) = AsyncStream.makeStream(of: HTTPResponse.self)
    socket.continuation.yield(LocalCall(request: request, answer: { answer.yield($0) }, hold: { fatalError("Held") }))
    let response = await answers.first { _ in true }
    #expect(response?.status == 200)
    return String(decoding: response?.body ?? Data(), as: UTF8.self)
  }

  /// The line a process opens, and Vortex holds.
  struct Line {
    let said = AsyncStream.makeStream(of: String.self)
    let end = AsyncStream.makeStream(of: Never.self)
    /// Vortex's own doing: `end` is over for it too once it no longer waits.
    let close = AsyncStream.makeStream(of: Never.self)

    /// The next thing Vortex says on it.
    func hear() async -> String? { await said.stream.first { _ in true } }
    /// Returns once Vortex has closed it.
    func closed() async { for await _ in close.stream {} }
  }

  func openLine(_ path: String = "/answers", pid: Int32 = 1) async -> Line {
    let line = Line()
    let request = HTTPRequest(method: "POST", path: path, headers: ["x-pid": "\(pid)", "x-entry": "cli", "x-attended": "1"], body: Data())
    let close: @Sendable () -> Void = {
      line.said.continuation.finish()
      [line.end, line.close].forEach { $0.continuation.finish() }
    }
    let held = LocalLine(
      send: { line.said.continuation.yield($0) },
      end: {
        line.said.continuation.yield($0)
        close()
      },
      closed: { for await _ in line.end.stream {} },
      close: close
    )
    let (waits, isHeld) = AsyncStream.makeStream(of: Never.self)
    socket.continuation.yield(LocalCall(request: request, answer: { _ in fatalError("Answered") }, hold: { isHeld.finish(); return held }))
    for await _ in waits {}
    return line
  }

  /// Nobody would click for it, and its line would stay for as long as it runs.
  @Test
  func aScriptHoldsNoLine() async {
    let bridge = makeBridge()
    let events = bridge.listen()
    await say("/answers", isAttended: false)
    _ = events
  }

  @Test
  func anAnswerGoesDownItsOwnChatsLine() async {
    let bridge = makeBridge()
    let events = bridge.listen()
    await say("/mod/turn", chat: Self.a, pid: 1)
    await say("/mod/turn", chat: Self.b, pid: 2)
    let (first, second) = await (openLine(pid: 1), openLine(pid: 2))
    async let isSent = bridge.answer(Self.b, 4, Answer(options: [1]))
    #expect(await second.hear() == #"{"answer":1,"chat":"\#(Self.b)","question":4}"#)
    // Not this one's.
    await say("/mod/answered", ["question": 4, "isSent": false], chat: Self.a, pid: 1)
    await say("/mod/answered", ["question": 3, "isSent": false], chat: Self.b, pid: 2)
    await say("/mod/answered", ["question": 4, "isSent": true], chat: Self.b, pid: 2)
    #expect(await isSent)
    first.said.continuation.finish()
    #expect(await first.hear() == nil)
    #expect(await events.prefix(2).map(\.chat.id).reduce(into: []) { $0.append($1) } == [Self.a, Self.b])
  }

  /// Whatever he writes stays one line, and no answer at all is none.
  @Test
  func hisWordsGoDownItsLineAsOneLine() async {
    let bridge = makeBridge()
    let events = bridge.listen()
    await say("/mod/turn")
    let line = await openLine()
    async let isSent = bridge.answer(Self.a, 2, Answer(words: "Так, \"але\":\n1. README/a 👍"))
    #expect(await line.hear() == #"{"chat":"\#(Self.a)","question":2,"text":"Так, \"але\":\n1. README/a 👍"}"#)
    await say("/mod/answered", ["question": 2, "isSent": true])
    #expect(await isSent)
    #expect(await !bridge.answer(Self.a, 2, Answer()))
    _ = events
  }

  @Test
  func withoutALineOrAWordForTwoSecondsItIsNotSent() async {
    let clock = ImmediateClock()
    let start = clock.now
    let bridge = makeBridge(clock: clock)
    let events = bridge.listen()
    #expect(await !bridge.answer(Self.a, 1, Answer(options: [0])))
    await say("/mod/turn")
    #expect(await !bridge.answer(Self.a, 1, Answer(options: [0])))
    #expect(start.duration(to: clock.now) == .zero)
    let line = await openLine()
    #expect(await !bridge.answer(Self.a, 1, Answer(options: [0])))
    #expect(start.duration(to: clock.now) == .seconds(2))
    #expect(await line.hear() == #"{"answer":0,"chat":"\#(Self.a)","question":1}"#)
    _ = events
  }

  @Test
  func aRefusalIsNotSent() async {
    let bridge = makeBridge()
    let events = bridge.listen()
    await say("/mod/turn")
    let line = await openLine()
    async let isSent = bridge.answer(Self.a, 1, Answer(options: [0]))
    _ = await line.hear()
    await say("/mod/answered", ["question": 1, "isSent": false])
    #expect(await !isSent)
    _ = events
  }

  /// A hook of his own held his words up for longer than `answer` waits, and then the chat has them.
  @Test
  func aLateYesCounts() async {
    let bridge = makeBridge(clock: ImmediateClock())
    let events = bridge.listen()
    await say("/mod/turn")
    let line = await openLine()
    #expect(await !bridge.answer(Self.a, 1, Answer(words: "Так")))
    _ = await line.hear()
    for isSent in [false, true] { await say("/mod/answered", ["question": 1, "isSent": isSent]) }
    await say("/mod/wrote")
    var kinds: [ChatEvent.Kind] = []
    for await event in events {
      kinds.append(event.kind)
      if event.kind == .wrote { break }
    }
    #expect(kinds == [.began, .took(1), .began, .wrote])
  }

  // MARK: - A hook that waits

  static let allow = #"{"hookSpecificOutput":{"decision":{"behavior":"allow"},"hookEventName":"PermissionRequest"}}"#

  /// A chat asks for a command: its hook's line, and the number the feature knows it by.
  func ask(_ command: String, chat: String = a, pid: Int32 = 1, _ events: inout AsyncStream<ChatEvent>.Iterator) async throws -> (line: Line, number: Int) {
    await say("/mod/turn", chat: chat, pid: pid)
    let answer = await say("/hook", ["hook_event_name": "PermissionRequest", "tool_name": "Bash", "tool_input": ["command": command]], chat: chat, pid: pid)
    let line = await openLine("/wait/\(answer)", pid: pid)
    await say("/mod/state", ["status": "waiting", "at": 0], chat: chat, pid: pid)
    while let event = await events.next() {
      if case let .waits(_, request?) = event.kind {
        #expect(event.chat.id == chat && request.lines?.map(\.text) == [command] && "\(request.number)" == answer)
        return (line, request.number)
      }
    }
    throw CancellationError()
  }

  /// Two chats ask, and each answer reaches the hook of the very request that was shown.
  @Test
  func aDecisionGoesDownTheLineOfItsOwnRequest() async throws {
    let bridge = makeBridge()
    var events = bridge.listen().makeAsyncIterator()
    let first = try await ask("ls", &events), second = try await ask("rm -rf /", chat: Self.b, pid: 2, &events)
    await bridge.decide(second.number, .deny)
    #expect(await second.line.hear()?.contains(#""behavior":"deny""#) == true)
    await second.line.closed()
    // The other one still waits, and a second click on the first card is none of its business.
    await bridge.decide(second.number, .allow)
    await bridge.decide(first.number, .allow)
    #expect(await first.line.hear() == Self.allow)
    await first.line.closed()
    #expect(await second.line.hear() == nil)
    #expect(await first.line.hear() == nil)
  }

  /// With its number the hook gets the file to look at, and the answers come once it has.
  @Test
  func theHookSaysWhereAFileLies() async throws {
    let bridge = makeBridge()
    var events = bridge.listen().makeAsyncIterator()
    await say("/mod/turn")
    #expect(await events.next()?.kind == .began)
    await say("/mod/state", ["status": "waiting", "at": Self.vortexBegan.timeIntervalSince1970 * 1000 - 20])
    #expect(await events.next()?.kind == .waits(.other))
    func ask(_ tool: String, _ input: [String: Any]) async -> [String] {
      await say("/hook", ["hook_event_name": "PermissionRequest", "tool_name": tool, "tool_input": input]).components(separatedBy: "\n")
    }
    let answer = await ask("Edit", ["file_path": "/a/$(x) b", "new_string": "c"])
    #expect(answer.count == 2 && answer.last == "/a/$(x) b")
    #expect(await events.next()?.kind == .waits(.file("$(x) b")))
    let number = try #require(answer.first.flatMap { Int($0) })
    let line = await openLine("/wait/\(number)")
    await say("/place/\(number)", text: "/c\n/$(x) b")
    guard case let .waits(_, request?)? = await events.next()?.kind else {
      Issue.record("Not asked")
      return
    }
    #expect(request.lines?.map(\.text) == ["/c/$(x) b", "/a/$(x) b", "c"] && request.lines?.first?.kind == .place)
    await bridge.decide(number, .deny)
    #expect(await line.hear()?.contains("deny") == true)
    // Every other request gets its number alone, and a word on none changes nothing.
    #expect(await ask("Bash", ["command": "ls"]).count == 1)
    for number in ["0", "x"] { #expect(await say("/place/\(number)", text: "/c\n") == "") }
  }

  /// In plan and auto mode Claude Code may ask only once every hook has ended, and this one would wait for a click on a card
  /// that nobody sees.
  @Test
  func aHookGoesAfterTwoSecondsUnlessItsChatWaits() async throws {
    let clock = ImmediateClock()
    let start = clock.now
    let bridge = makeBridge(clock: clock)
    var events = bridge.listen().makeAsyncIterator()
    await say("/mod/turn")
    #expect(await events.next()?.kind == .began)
    let number = await say("/hook", ["hook_event_name": "PermissionRequest", "tool_name": "Bash", "tool_input": ["command": "ls"]])
    let line = await openLine("/wait/\(number)")
    await line.closed()
    #expect(await line.hear() == nil)
    #expect(start.duration(to: clock.now) == .seconds(2))
    await say("/mod/state", ["status": "waiting", "at": Self.vortexBegan.timeIntervalSince1970 * 1000 + 100])
    #expect(await events.next()?.kind == .waits(.command("ls", reason: nil)))
  }

  /// Claude Code asks by itself then, as it did all the time.
  @Test
  func aSecondWaitGetsNothing() async throws {
    let bridge = makeBridge()
    var events = bridge.listen().makeAsyncIterator()
    let (line, number) = try await ask("ls", &events)
    #expect(await say("/wait/\(number)") == "")
    for stranger in ["/wait/7", "/wait/", "/wait/x", "/wait/-1", "/wait/99999999999999999999"] { #expect(await say(stranger) == "") }
    await bridge.decide(number, .allow)
    #expect(await line.hear() == Self.allow)
  }

  /// A program that says what the mod says makes a card come or go, and that is all.
  @Test
  func wordsOfTheModAnswerNothing() async throws {
    let bridge = makeBridge()
    var events = bridge.listen().makeAsyncIterator()
    let (line, number) = try await ask("ls", &events)
    await say("/mod/answered", ["question": number, "isSent": true])
    await say("/mod/state", ["status": "busy", "at": Self.vortexBegan.timeIntervalSince1970 * 1000 + 1000])
    await line.closed()
    #expect(await line.hear() == nil)
    // The click that was on its way then goes nowhere.
    await bridge.decide(number, .allow)
    #expect(await line.hear() == nil)
  }

  /// The feature is switched off, or Vortex quits.
  @Test
  func aClosedStreamLetsEveryHookGo() async throws {
    let bridge = makeBridge()
    let (asked, isAsked) = AsyncStream.makeStream(of: Line.self)
    let reading = Task {
      var events = bridge.listen().makeAsyncIterator()
      try await isAsked.yield(ask("ls", &events).line)
      while await events.next() != nil {}
    }
    let line = try #require(await asked.first { _ in true })
    reading.cancel()
    await line.closed()
    #expect(await line.hear() == nil)
  }

  /// A process that goes takes the hooks of its chats along, and nothing is said to them.
  @Test
  func aProcessThatEndsLetsItsHooksGo() async throws {
    let bridge = makeBridge()
    var events = bridge.listen().makeAsyncIterator()
    let (line, _) = try await ask("ls", pid: 7, &events)
    seven.continuation.finish()
    await line.closed()
    #expect(await line.hear() == nil)
  }

  /// What can't be answered here, and what isn't even a request, holds no hook up.
  @Test
  func aHookWithoutANumberIsAnsweredAtOnce() async {
    let bridge = makeBridge()
    let events = bridge.listen()
    let request: [String: Any] = ["hook_event_name": "PermissionRequest", "tool_name": "Bash", "tool_input": ["command": "ls"]]
    // Before its mod has spoken.
    #expect(await say("/hook", request) == "")
    await say("/mod/turn")
    #expect(await say("/hook", request, isAttended: false) == "")
    #expect(await say("/hook", request.merging(["tool_name": "AskUserQuestion"]) { $1 }) == "")
    #expect(await say("/hook", ["hook_event_name": "PermissionRequest"]) == "")
    #expect(await Int(say("/hook", request)) != nil)
    _ = events
  }

  // MARK: - Lines

  /// The mod opens a line anew when it finds the last one gone.
  @Test
  func aNewLineTakesTheOldOnesPlace() async {
    let bridge = makeBridge()
    let events = bridge.listen()
    await say("/mod/turn")
    let old = await openLine()
    let new = await openLine()
    await old.closed()
    async let isSent = bridge.answer(Self.a, 1, Answer(options: [0]))
    #expect(await new.hear() == #"{"answer":0,"chat":"\#(Self.a)","question":1}"#)
    await say("/mod/answered", ["question": 1, "isSent": true])
    #expect(await isSent)
    _ = events
  }

  /// And closes every line: a chat opens a new one only when it finds the last one gone.
  @Test
  func aClosedStreamStopsListening() async {
    let bridge = makeBridge()
    let (stopped, stop) = AsyncStream.makeStream(of: Never.self)
    socket.continuation.onTermination = { _ in stop.finish() }
    let reading = Task { for await _ in bridge.listen() {} }
    let line = await openLine(pid: 7)
    reading.cancel()
    for await _ in stopped {}
    await line.closed()
    seven.continuation.finish()
  }

  /// It failed, or its file was taken away, maybe with the plugin's files.
  @Test
  func aListenerThatEndsIsFollowedByAnother() async {
    let first = AsyncStream.makeStream(of: LocalCall.self)
    let sockets = LockIsolated([first.stream, socket.stream])
    let written = LockIsolated<Set<String>>([])
    let clock = ImmediateClock()
    let start = clock.now
    let bridge = withDependencies {
      $0.fileClient.read = { _ in throw CocoaError(.fileNoSuchFile) }
      $0.fileClient.write = { _, file in written.withValue { _ = $0.insert(file.lastPathComponent) } }
    } operation: {
      makeBridge(clock: clock, sockets: {
        try sockets.withValue {
          guard !$0.isEmpty else { throw POSIXError(.EEXIST) }
          return $0.removeFirst()
        }
      })
    }
    var events = bridge.listen().makeAsyncIterator()
    #expect(written.value == [])
    first.continuation.finish()
    await say("/mod/turn")
    #expect(await events.next()?.kind == .began)
    #expect(start.duration(to: clock.now) == .seconds(5))
    #expect(written.value == ["marketplace.json", "plugin.json", "hooks.json", "register.js"])
    // Something else lies where its file was: it can't listen any more, and says so by its end.
    socket.continuation.finish()
    while await events.next() != nil {}
  }

  /// `kill -9`: the process itself tells, and nothing goes down its line any more.
  @Test
  func aProcessThatEndsTakesItsLineAlong() async {
    let bridge = makeBridge()
    var events = bridge.listen().makeAsyncIterator()
    await say("/mod/turn", pid: 7)
    let line = await openLine(pid: 7)
    #expect(await events.next()?.kind == .began)
    seven.continuation.finish()
    #expect(await events.next()?.kind == .closed)
    await line.closed()
    #expect(await !bridge.answer(Self.a, 1, Answer(options: [0])))
  }

  /// A chat without a name that stops is looked up, and one with a name isn't.
  @Test
  func theNameComesAsTheChatStops() async {
    let list = #"[{"pid":1,"sessionId":"\#(Self.a)","cwd":"/Users/me/proj","name":"Fix the login","startedAt":1},"#
      + #"{"pid":2,"sessionId":"\#(Self.b)","cwd":"/Users/me/proj","name":"proj-e4","startedAt":1}]"#
    let bridge = makeBridge(lists: list)
    var events = bridge.listen().makeAsyncIterator()
    await say("/mod/turn")
    #expect(await events.next()?.chat.name == nil)
    #expect(runs.value == [])
    await say("/mod/end", ["reason": "answer"])
    #expect(await events.next()?.chat.name == nil)
    let named = await events.next()
    #expect(named?.kind == .named && named?.chat.name == "Fix the login")
    #expect(runs.value == [.version, .chats])
    await say("/mod/end", ["reason": "answer"])
    #expect(await events.next()?.chat.name == "Fix the login")
    #expect(runs.value == [.version, .chats])
  }

  /// So it does as the chat stands still, also for what can be answered here, whose first word is that request.
  @Test(arguments: [true, false])
  func theNameComesAsTheChatWaits(canBeAnswered: Bool) async throws {
    let list = #"[{"pid":1,"sessionId":"\#(Self.a)","cwd":"/Users/me/proj","name":"Fix the login","startedAt":1}]"#
    let bridge = makeBridge(lists: list)
    var events = bridge.listen().makeAsyncIterator()
    if canBeAnswered {
      _ = try await ask("ls", &events)
    } else {
      await say("/mod/state", ["status": "waiting", "at": 0])
      #expect(await events.next()?.kind == .waits(.other))
    }
    #expect(await events.next()?.chat.name == "Fix the login")
  }

  /// The list tells that it waits, and from then on the bridge knows: the chat tells the end of it as of any other wait.
  @Test(arguments: ["/mod/state", "/hook"])
  func whatWaitedBeforeVortexCameEndsAsAnyOther(path: String) async {
    let list = #"[{"pid":1,"sessionId":"\#(Self.a)","cwd":"/Users/me/proj","status":"waiting","waitingFor":"permission prompt","startedAt":500001}]"#
    let plugins = #"[{"id":"vortex-notch@vortex-local","enabled":true,"installedAt":"1970-01-01T00:08:20.000Z"}]"#
    let bridge = makeBridge(lists: list, plugins: plugins)
    var events = bridge.listen().makeAsyncIterator()
    for _ in 0..<2 { #expect(await bridge.openChats()?.map(\.status) == [.waiting]) }
    // With the mod its state says so, in an old terminal the next word.
    await say(path, ["status": "busy", "at": 1_000_000, "hook_event_name": "UserPromptSubmit"])
    #expect(await events.next()?.kind == .goesOn)
  }

  /// A chat's own word while `claude` is still at work is newer than its list: one goes on, one asks in an old terminal, one
  /// has ended. One that is silent waits as the list says.
  @Test
  func whatAChatSaysMeanwhileBeatsTheList() async {
    let id = "0a1b2c3d-0000-4000-8000-000000000", ended = id + "003", silent = id + "004"
    let listed = [(1, Self.a, "waiting"), (2, Self.b, "busy"), (3, ended, "waiting"), (4, silent, "waiting")].map { pid, id, status in
      #"{"cwd":"/Users/me/proj","pid":\#(pid),"sessionId":"\#(id)","status":"\#(status)","waitingFor":"permission prompt","startedAt":500001}"#
    }
    let plugins = #"[{"id":"vortex-notch@vortex-local","enabled":true,"installedAt":"1970-01-01T00:08:20.000Z"}]"#
    let isFirst = LockIsolated(true)
    let bridge = makeBridge(lists: "[\(listed.joined(separator: ","))]", plugins: plugins, meanwhile: { command in
      // The list has been read by now.
      guard command == .plugins, isFirst.withValue({ isFirst in defer { isFirst = false }; return isFirst }) else { return }
      await say("/mod/state", ["status": "busy", "at": 1_000_000])
      await say("/hook", ["hook_event_name": "PermissionRequest", "tool_name": "Bash", "tool_input": ["command": "ls"]], chat: Self.b, pid: 2)
      await say("/hook", ["hook_event_name": "SessionEnd", "reason": "other"], chat: ended, pid: 3)
    })
    let events = bridge.listen()
    let open = await bridge.openChats()
    #expect(open?.map(\.chat.id) == [Self.a, Self.b, silent] && open?.map(\.status) == [nil, nil, .waiting])
    // The next list is asked for after those words.
    #expect(await bridge.openChats()?.prefix(2).map(\.status) == [.waiting, .working])
    _ = events
  }

  /// Spoke; started before the plugin came; after it and before this Vortex; after Vortex, and silent; started before the
  /// plugin came, but its mod has called. A script, a chat in the background and one whose process is gone aren't open.
  @Test
  func whoIsHeard() async {
    let id = "0a1b2c3d-0000-4000-8000-000000000"
    let listed = [
      #""pid":1,"sessionId":"\#(Self.a)","name":"proj-e4","status":"waiting","waitingFor":"input needed","startedAt":100000"#,
      #""pid":2,"sessionId":"\#(id)002","status":"busy","startedAt":499999"#,
      #""pid":9,"sessionId":"\#(id)003","name":"Fix the login","status":"idle","startedAt":500001"#,
      #""pid":4,"sessionId":"\#(id)004","status":"waiting","waitingFor":"dialog open","startedAt":1000001"#,
      #""pid":5,"sessionId":"\#(id)005","status":"busy","startedAt":500001"#,
      #""sessionId":"\#(id)006","startedAt":500001"#,
      #""pid":6,"sessionId":"../../x","startedAt":500001"#,
      #""pid":7,"kind":"background","sessionId":"\#(id)007","startedAt":500001"#,
      #""pid":8,"sessionId":"\#(id)008","startedAt":100000"#,
    ].map { #"{"cwd":"/Users/me/proj",\#($0)}"# }
    let plugins = #"[{"id":"vortex-notch@vortex-local","enabled":true,"installedAt":"1970-01-01T00:08:20.000Z"}]"#
    let bridge = makeBridge(lists: "[\(listed.joined(separator: ","))]", plugins: plugins)
    let events = bridge.listen()
    await say("/hook", ["hook_event_name": "SessionStart"])
    await say("/hook", ["hook_event_name": "SessionStart"], chat: id + "005", pid: 5, isAttended: false)
    _ = await (openLine(), openLine(pid: 8))
    func chat(_ id: String, _ name: String? = nil, home: Chat.Home = .app(nil), hasMod: Bool = false) -> Chat {
      Chat(id: id, folder: "proj", name: name, home: home, hasMod: hasMod)
    }
    let open = await bridge.openChats()
    #expect(open == [
      OpenChat(chat: chat(Self.a, hasMod: true), status: .waiting, isHeard: true),
      OpenChat(chat: chat(id + "002", home: .app(ChatBookTests.iTerm)), status: .working, isHeard: false),
      OpenChat(chat: chat(id + "003", "Fix the login", home: .claudeApp), status: .idle, isHeard: true),
      OpenChat(chat: chat(id + "004"), status: .idle, isHeard: false),
      OpenChat(chat: chat(id + "008", hasMod: true), status: .idle, isHeard: true),
    ])
    _ = events
    #expect(await makeBridge().openChats() == nil)
  }
}
