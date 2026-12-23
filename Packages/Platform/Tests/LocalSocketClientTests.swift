import ComposableArchitecture
import Darwin
import Foundation
import Network
import Testing

@testable import VortexPlatform

/// Real socket files in a folder of the test's own. The time limit only stops a hang.
@Suite(.timeLimit(.minutes(ProcessInfo.processInfo.environment["CI"] == nil ? 1 : 10)))
struct LocalSocketClientTests {
  /// Short, as a socket's path holds 103 bytes.
  let folder = FileManager.default.temporaryDirectory.appending(path: "vs-\(UUID().uuidString.prefix(8))")
  var file: URL { folder.appending(path: "s") }

  /// Listens as the live client does, and hands each call to `handle`. Returns once the file is there.
  func listen(
    clock: any Clock<Duration> = ContinuousClock(),
    _ handle: @escaping @Sendable (LocalCall) -> Void = { $0.answer(HTTPResponse(status: 200)) }
  ) async throws -> Task<Void, Never> {
    let calls = try LocalSocket.calls(at: file, clock: clock)
    let listening = Task {
      for await call in calls { handle(call) }
    }
    while permissions(file) != 0o600 {
      try Task.checkCancellation()
      await Task.yield()
    }
    return listening
  }

  func permissions(_ file: URL) -> Int? {
    (try? FileManager.default.attributesOfItem(atPath: file.path))?[.posixPermissions] as? Int
  }

  @Test
  func aCallIsReadAndAnswered() async throws {
    defer { try? FileManager.default.removeItem(at: folder) }
    let heard = LockIsolated<[HTTPRequest]>([])
    let listening = try await listen { call in
      heard.withValue { $0.append(call.request) }
      call.answer(HTTPResponse(status: 200))
    }
    // Two pieces, as a long body comes.
    let program = Program(file)
    program.send("POST /hook HTTP/1.1\r\nHost: vortex\r\nx-pid: 7\r\nContent-Length: 2\r\n\r\n{")
    program.send("}")
    #expect(await program.hearAll() == "HTTP/1.1 200 OK\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
    #expect(heard.value == [
      HTTPRequest(
        method: "POST", path: "/hook", headers: ["host": "vortex", "x-pid": "7", "content-length": "2"], body: Data("{}".utf8)
      ),
    ])
    listening.cancel()
  }

  /// Another user of this Mac can neither open the folder nor the file, whatever their modes were before.
  @Test
  func theFileIsThisUsersAlone() async throws {
    defer { try? FileManager.default.removeItem(at: folder) }
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o755])
    let listening = try await listen()
    #expect(permissions(file) == 0o600)
    #expect(permissions(folder) == 0o700)
    listening.cancel()
  }

  /// A crash leaves the socket behind; anything else at its path isn't Vortex's to delete.
  @Test
  func aStaleSocketIsReplacedAndAnotherFileIsNot() async throws {
    defer { try? FileManager.default.removeItem(at: folder) }
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try leaveASocket(at: file)
    let listening = try await listen()
    #expect(await Program.call(file).hasPrefix("HTTP/1.1 200"))
    listening.cancel()

    let note = folder.appending(path: "note")
    try Data("mine".utf8).write(to: note)
    #expect(throws: POSIXError(.EEXIST)) { try LocalSocket.calls(at: note) }
    #expect(try Data(contentsOf: note) == Data("mine".utf8))
  }

  @Test
  func theFileGoesWithTheListener() async throws {
    defer { try? FileManager.default.removeItem(at: folder) }
    let first = try await listen()
    first.cancel()
    await first.value
    #expect(permissions(file) == nil)
    // A listener that comes before the last one has gone keeps its own file.
    let second = try await listen()
    let third = try await listen()
    second.cancel()
    await second.value
    #expect(await Program.call(file).hasPrefix("HTTP/1.1 200"))
    third.cancel()
    await third.value
    #expect(permissions(file) == nil)
  }

  /// Nothing reaches it any more: whoever reads must listen anew.
  @Test(arguments: [true, false])
  func theStreamEndsWithoutItsFile(goesWithItsFolder: Bool) async throws {
    defer { try? FileManager.default.removeItem(at: folder) }
    let listening = try await listen()
    // Another file beside it may come and go.
    let note = folder.appending(path: "note")
    try Data().write(to: note)
    try FileManager.default.removeItem(at: note)
    #expect(await Program.call(file).hasPrefix("HTTP/1.1 200"))
    try FileManager.default.removeItem(at: goesWithItsFolder ? folder : file)
    await withTaskCancellationHandler { await listening.value } onCancel: { listening.cancel() }
    #expect(!Task.isCancelled)
  }

  @Test
  func moreThanAMegabyteIsRefusedAndTheNextCallWorks() async throws {
    defer { try? FileManager.default.removeItem(at: folder) }
    let heard = LockIsolated(0)
    let listening = try await listen { call in
      heard.withValue { $0 += 1 }
      call.answer(HTTPResponse(status: 200))
    }
    let long = Program(file)
    long.send("POST /hook HTTP/1.1\r\nContent-Length: \(HTTPRequest.maxBody + 1)\r\n\r\n")
    #expect(await long.hearAll().hasPrefix("HTTP/1.1 400"))
    #expect(heard.value == 0)
    #expect(await Program.call(file).hasPrefix("HTTP/1.1 200"))
    #expect(heard.value == 1)
    listening.cancel()
  }

  @Test
  func aCallThatStopsHalfwayIsDropped() async throws {
    defer { try? FileManager.default.removeItem(at: folder) }
    let clock = PermissionFeedTests.ManualClock()
    var sleeps = clock.sleeps.makeAsyncIterator()
    let listening = try await listen(clock: clock)
    let program = Program(file)
    program.send("POST /hook HTTP/1.1\r\nContent-Length: 9\r\n\r\n{")
    #expect(await sleeps.next() == .seconds(5))
    clock.advance(by: .seconds(5))
    #expect(await program.hearAll() == "")
    listening.cancel()
  }

  /// It would wait for an answer that nobody gives.
  @Test
  func aCallThatComesAsNobodyListensIsClosed() async throws {
    defer { try? FileManager.default.removeItem(at: folder) }
    let listening = try await listen()
    let program = Program(file)
    program.send("POST /hook HTTP/1.1\r\n")
    // One after the other: as this one is answered, the first is connected.
    #expect(await Program.call(file).hasPrefix("HTTP/1.1 200"))
    listening.cancel()
    await listening.value
    program.send("\r\n")
    #expect(await program.hearAll() == "")
  }

  @Test
  func aHeldCallGetsLinesAndSaysWhenTheOtherSideGoes() async throws {
    defer { try? FileManager.default.removeItem(at: folder) }
    let (lines, held) = AsyncStream.makeStream(of: LocalLine.self)
    let listening = try await listen { held.yield($0.hold()) }
    var iterator = lines.makeAsyncIterator()

    let program = Program(file)
    program.send("POST /answers HTTP/1.1\r\n\r\n")
    let line = try #require(await iterator.next())
    line.send(#"{"question":1,"answer":0}"#)
    let head = "HTTP/1.1 200 OK\r\nConnection: close\r\n\r\n"
    let said = head + #"{"question":1,"answer":0}"# + "\n"
    #expect(await program.hear(said.utf8.count) == said)
    program.connection.cancel()
    await line.closed()

    // Closed from here, the other side hears the end, and nobody waits for it any more.
    let other = Program(file)
    other.send("POST /answers HTTP/1.1\r\n\r\n")
    let second = try #require(await iterator.next())
    #expect(await other.hear(head.utf8.count) == head)
    second.close()
    #expect(await other.hearAll() == "")
    await second.closed()
    listening.cancel()
  }

  /// Said and closed in one: a line that is sent and then closed gets lost every time.
  @Test(arguments: [100, 300_000])
  func aLastLineArrivesWhole(length: Int) async throws {
    defer { try? FileManager.default.removeItem(at: folder) }
    let line = String(repeating: "x", count: length)
    let listening = try await listen { $0.hold().end(line) }
    let whole = "HTTP/1.1 200 OK\r\nConnection: close\r\n\r\n\(line)\n"
    for _ in 0..<20 {
      let program = Program(file)
      program.send("POST /wait/1 HTTP/1.1\r\n\r\n")
      let heard = await program.hear(whole.utf8.count)
      #expect(heard == whole, "\(heard.utf8.count) of \(whole.utf8.count)")
      #expect(await program.hearAll() == "")
    }
    listening.cancel()
  }

  /// An app starts with room for 256, and each call is one.
  @Test
  func aThousandFilesMayBeOpen() async throws {
    defer { try? FileManager.default.removeItem(at: folder) }
    var limit = rlimit()
    getrlimit(RLIMIT_NOFILE, &limit)
    let before = limit
    defer { withUnsafePointer(to: before) { _ = setrlimit(RLIMIT_NOFILE, $0) } }
    for (files, then) in [(1000, 1024), (1500, 1500)] as [(rlim_t, rlim_t)] {
      limit.rlim_cur = files
      setrlimit(RLIMIT_NOFILE, &limit)
      try await listen().cancel()
      getrlimit(RLIMIT_NOFILE, &limit)
      #expect(limit.rlim_cur == then)
    }
  }

  @Test
  func aPathOver103BytesThrows() throws {
    defer { try? FileManager.default.removeItem(at: folder) }
    let room = 103 - folder.path.utf8.count - 1
    let longest = folder.appending(path: String(repeating: "s", count: room))
    #expect(longest.path.utf8.count == 103)
    _ = try LocalSocket.calls(at: longest)
    #expect(throws: POSIXError(.ENAMETOOLONG)) {
      try LocalSocket.calls(at: folder.appending(path: String(repeating: "s", count: room + 1)))
    }
  }

  /// What a crash leaves: a socket file nobody listens at.
  func leaveASocket(at file: URL) throws {
    var address = sockaddr_un()
    address.sun_family = sa_family_t(AF_UNIX)
    withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: file.path.utf8) }
    let descriptor = socket(AF_UNIX, SOCK_STREAM, 0)
    defer { close(descriptor) }
    let isBound = withUnsafePointer(to: &address) {
      $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(descriptor, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
    }
    try #require(isBound == 0)
  }

  /// A local program at the socket file, as `curl --unix-socket` is.
  struct Program {
    let connection: NWConnection

    init(_ file: URL) {
      connection = NWConnection(to: .unix(path: file.path), using: .tcp)
      connection.start(queue: .global())
    }

    /// What a whole call, with nothing in it, hears.
    static func call(_ file: URL) async -> String {
      let program = Program(file)
      program.send("POST /hook HTTP/1.1\r\n\r\n")
      return await program.hearAll()
    }

    func send(_ text: String) {
      connection.send(content: Data(text.utf8), completion: .contentProcessed { _ in })
    }

    /// The next `count` bytes; fewer if the other side closes before, or the test's time is up.
    func hear(_ count: Int) async -> String {
      await withTaskCancellationHandler {
        await withCheckedContinuation { continuation in
          connection.receive(minimumIncompleteLength: count, maximumLength: count) { data, _, _, _ in
            continuation.resume(returning: String(decoding: data ?? Data(), as: UTF8.self))
          }
        }
      } onCancel: {
        connection.cancel()
      }
    }

    /// Everything until the other side closes.
    func hearAll() async -> String {
      var all = ""
      while true {
        let piece = await hear(1)
        guard !piece.isEmpty else { return all }
        all += piece
      }
    }
  }
}

#if DEBUG
  /// In the simulated clients' suite, which changes the simulation one test at a time.
  extension QAClientsTests {
    /// A QA run opens no socket: `sim call` is the program, and what Vortex says back lands in the log.
    @Test
    @MainActor
    func localCallsComeOnlyFromTheSimCommand() async throws {
      let file = FileManager.default.temporaryDirectory.appending(path: "vs-\(UUID().uuidString)/s")
      #expect(throws: QAError.self) { try QASystem.shared.simulate(["call": "", "path": "/hook"]) }
      var calls = try LocalSocketClient.qa.calls(file).makeAsyncIterator()
      #expect(!FileManager.default.fileExists(atPath: file.deletingLastPathComponent().path))
      #expect(throws: QAError.self) { try QASystem.shared.simulate(["call": ""]) }

      _ = try QASystem.shared.simulate(["call": "", "path": "/hook", "pid": "7", "attended": "1", "entry": "cli", "app": "com.example.terminal"])
      let hook = try #require(await calls.next())
      #expect(hook.request == HTTPRequest(
        method: "POST", path: "/hook",
        headers: ["x-pid": "7", "x-attended": "1", "x-entry": "cli", "x-app": "com.example.terminal"], body: Data()
      ))
      hook.answer(HTTPResponse(status: 200))
      #expect(QALog.events.value.last { $0.client == "localSocket" }?.detail == ["path": "/hook", "pid": "7", "status": "200"])

      _ = try QASystem.shared.simulate(["call": "", "path": "/answers", "pid": "7"])
      let line = try #require(await calls.next()).hold()
      line.send(#"{"question":1,"answer":0}"#)
      #expect(QALog.events.value.last { $0.client == "localSocket" }?.detail == [
        "path": "/answers", "pid": "7", "line": #"{"question":1,"answer":0}"#,
      ])
      line.end("the last one")
      #expect(QALog.events.value.last { $0.client == "localSocket" }?.detail["line"] == "the last one")
      await line.closed()
    }
  }
#endif
