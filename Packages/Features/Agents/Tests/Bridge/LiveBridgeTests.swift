import ComposableArchitecture
import Foundation
import Testing
import VortexPlatform

@testable import FeatureAgents

/// The live bridge with a stand-in for the socket file: the tests say what Claude Code's processes say.
@Suite(.timeLimit(.minutes(ProcessInfo.processInfo.environment["CI"] == nil ? 1 : 10)))
struct LiveBridgeTests {
  static let a = "0a1b2c3d-0000-4000-8000-00000000000a"
  static let b = "0a1b2c3d-0000-4000-8000-00000000000b"
  static let vortexBegan = Date(timeIntervalSince1970: 1000)

  let socket = AsyncStream.makeStream(of: LocalCall.self)
  /// Process 7 lives until this ends, and who waits for that wakes for nothing else.
  let seven = AsyncStream.makeStream(of: Never.self)
  let runs = LockIsolated<[ClaudeCommand]>([])

  /// `lists` is what `claude` says of the chats, `plugins` of the plugins; `apps` run now, which the main thread tells;
  /// `sockets` are listened at one after another.
  func makeBridge(
    lists chats: String? = nil, plugins: String? = nil, apps: @escaping @Sendable () async -> [AppInfo] = { [] },
    clock: any Clock<Duration> = TestClock(), sockets: (@Sendable () throws -> AsyncStream<LocalCall>)? = nil
  ) -> LiveBridge {
    withDependencies {
      $0.localSocketClient.calls = { [socket] _ in try sockets?() ?? socket.stream }
      $0.appsClient.running = apps
      // Process 2 runs in a terminal.
      $0.appsClient.hosting = { $0 == 2 ? ChatBookTests.iTerm : nil }
      $0.claudeCodeClient.copies = { [URL(fileURLWithPath: "/opt/homebrew/bin/claude")] }
      $0.claudeCodeClient.run = { [runs] _, command in
        runs.withValue { $0.append(command) }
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

  /// A process says something of its chat; returns once Vortex has answered.
  func say(_ path: String, _ more: [String: Any] = [:], chat: String = a, pid: Int32 = 1, isAttended: Bool = true) async {
    let body = more.merging(["session_id": chat, "cwd": "/Users/me/proj"]) { $1 }
    let request = HTTPRequest(
      method: "POST", path: path, headers: ["x-pid": "\(pid)", "x-entry": "cli", "x-attended": isAttended ? "1" : "0"],
      body: (try? JSONSerialization.data(withJSONObject: body)) ?? Data()
    )
    let (answers, answer) = AsyncStream.makeStream(of: HTTPResponse.self)
    socket.continuation.yield(LocalCall(request: request, answer: { answer.yield($0) }, hold: { fatalError("Held") }))
    #expect(await answers.first { _ in true }?.status == 200)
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

  func openLine(pid: Int32 = 1) async -> Line {
    let line = Line()
    let request = HTTPRequest(method: "POST", path: "/answers", headers: ["x-pid": "\(pid)", "x-entry": "cli", "x-attended": "1"], body: Data())
    let held = LocalLine(
      send: { line.said.continuation.yield($0) },
      closed: { for await _ in line.end.stream {} },
      close: { [line.end, line.close].forEach { $0.continuation.finish() } }
    )
    let (waits, isHeld) = AsyncStream.makeStream(of: Never.self)
    socket.continuation.yield(LocalCall(request: request, answer: { _ in fatalError("Answered") }, hold: { isHeld.finish(); return held }))
    for await _ in waits {}
    return line
  }

  /// Claude Code waits for a hook as its chat ends, and the mod for each word before it says the next.
  @Test
  func aWordIsAnsweredWhileTheMainThreadIsBusy() async {
    let (free, isFree) = AsyncStream.makeStream(of: Never.self)
    let bridge = makeBridge(apps: {
      for await _ in free {}
      return []
    })
    var events = bridge.listen().makeAsyncIterator()
    await say("/hook", ["hook_event_name": "SessionStart"])
    isFree.finish()
    #expect(await events.next()?.kind == .opened)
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
    async let isSent = bridge.answer(Self.b, 4, 1)
    #expect(await second.hear() == #"{"chat":"\#(Self.b)","question":4,"answer":1}"#)
    // Not this one's.
    await say("/mod/answered", ["question": 4, "isSent": false], chat: Self.a, pid: 1)
    await say("/mod/answered", ["question": 3, "isSent": false], chat: Self.b, pid: 2)
    await say("/mod/answered", ["question": 4, "isSent": true], chat: Self.b, pid: 2)
    #expect(await isSent)
    first.said.continuation.finish()
    #expect(await first.hear() == nil)
    #expect(await events.prefix(2).map(\.chat.id).reduce(into: []) { $0.append($1) } == [Self.a, Self.b])
  }

  @Test
  func withoutALineOrAWordForTwoSecondsItIsNotSent() async {
    let clock = ImmediateClock()
    let start = clock.now
    let bridge = makeBridge(clock: clock)
    let events = bridge.listen()
    #expect(await !bridge.answer(Self.a, 1, 0))
    await say("/mod/turn")
    #expect(await !bridge.answer(Self.a, 1, 0))
    #expect(start.duration(to: clock.now) == .zero)
    let line = await openLine()
    #expect(await !bridge.answer(Self.a, 1, 0))
    #expect(start.duration(to: clock.now) == .seconds(2))
    #expect(await line.hear() == #"{"chat":"\#(Self.a)","question":1,"answer":0}"#)
    _ = events
  }

  @Test
  func aRefusalIsNotSent() async {
    let bridge = makeBridge()
    let events = bridge.listen()
    await say("/mod/turn")
    let line = await openLine()
    async let isSent = bridge.answer(Self.a, 1, 0)
    _ = await line.hear()
    await say("/mod/answered", ["question": 1, "isSent": false])
    #expect(await !isSent)
    _ = events
  }

  /// The mod opens a line anew when it finds the last one gone.
  @Test
  func aNewLineTakesTheOldOnesPlace() async {
    let bridge = makeBridge()
    let events = bridge.listen()
    await say("/mod/turn")
    let old = await openLine()
    let new = await openLine()
    await old.closed()
    async let isSent = bridge.answer(Self.a, 1, 0)
    #expect(await new.hear() == #"{"chat":"\#(Self.a)","question":1,"answer":0}"#)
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
    #expect(await !bridge.answer(Self.a, 1, 0))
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
