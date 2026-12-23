import ComposableArchitecture
import Foundation
import Network
import os

/// Programs of this user talk to Vortex over a socket file, in HTTP, as `curl --unix-socket` does. It has no port, so
/// nothing on a network reaches it, and no token: macOS opens the file and its folder to this user alone.
@DependencyClient
public struct LocalSocketClient: Sendable {
  /// Listens at `file` for as long as the stream is read; then the file goes. Each call comes out once all of it has
  /// come: one over a megabyte is refused, one that takes longer than 5 s to come is dropped. The stream ends by itself
  /// when nothing can reach the listener any more: it failed, or its file was taken away.
  ///
  /// Throws for a path longer than `longestPath` and when something else than a socket is there.
  public var calls: @Sendable (_ file: URL) throws -> AsyncStream<LocalCall>

  /// The system's `sockaddr_un` has room for 104 bytes, the last of them a zero.
  public static let longestPath = 103
}

/// What a program asks; it waits until Vortex answers or holds the call.
public struct LocalCall: Sendable {
  public var request: HTTPRequest
  /// Answers, and closes the connection.
  public var answer: @Sendable (HTTPResponse) -> Void
  /// Answers 200 and keeps the connection, to say more on it later.
  public var hold: @Sendable () -> LocalLine

  public init(
    request: HTTPRequest,
    answer: @escaping @Sendable (HTTPResponse) -> Void,
    hold: @escaping @Sendable () -> LocalLine
  ) {
    self.request = request
    self.answer = answer
    self.hold = hold
  }
}

/// A call that Vortex holds.
public struct LocalLine: Identifiable, Sendable {
  public let id = UUID()
  /// Says one line.
  public var send: @Sendable (String) -> Void
  /// Says the last one, and closes once it is out: `close` right after `send` would swallow it.
  public var end: @Sendable (String) -> Void
  /// Returns once the other side has gone, or Vortex closed the line.
  public var closed: @Sendable () async -> Void
  public var close: @Sendable () -> Void

  public init(
    send: @escaping @Sendable (String) -> Void,
    end: @escaping @Sendable (String) -> Void,
    closed: @escaping @Sendable () async -> Void,
    close: @escaping @Sendable () -> Void
  ) {
    self.send = send
    self.end = end
    self.closed = closed
    self.close = close
  }
}

extension LocalSocketClient: DependencyKey {
  public static let liveValue = LocalSocketClient(calls: { try LocalSocket.calls(at: $0) })

  public static let testValue = LocalSocketClient()
}

extension DependencyValues {
  public var localSocketClient: LocalSocketClient {
    get { self[LocalSocketClient.self] }
    set { self[LocalSocketClient.self] = newValue }
  }
}

enum LocalSocket {
  /// How long a call may take to come.
  static let arrivalTime: Duration = .seconds(5)

  static func calls(at file: URL, clock: any Clock<Duration> = ContinuousClock()) throws -> AsyncStream<LocalCall> {
    let path = file.path
    guard path.utf8.count <= LocalSocketClient.longestPath else { throw POSIXError(.ENAMETOOLONG) }
    let files = FileManager.default
    let folder = file.deletingLastPathComponent().path
    try files.createDirectory(atPath: folder, withIntermediateDirectories: true)
    try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder)
    // The system never takes a socket's file away, and lets nobody listen where one is.
    if let there = try? files.attributesOfItem(atPath: path) {
      guard there[.type] as? FileAttributeType == .typeSocket else { throw POSIXError(.EEXIST) }
      try files.removeItem(atPath: path)
    }

    makeRoom()
    let parameters = NWParameters.tcp
    parameters.requiredLocalEndpoint = .unix(path: path)
    let listener = try NWListener(using: parameters)
    // The listener doesn't notice that its file is gone, alone or with the folder; the folder tells.
    let descriptor = open(folder, O_EVTONLY)
    guard descriptor >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    let watch = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: [.write, .delete, .rename], queue: queue)
    watch.setCancelHandler { close(descriptor) }
    let (calls, continuation) = AsyncStream.makeStream(of: LocalCall.self)
    // The file this listener made, by its number: a newer listener may have put its own at the path by the end.
    let number = LockIsolated<Int?>(nil)
    @Sendable func numberThere() -> Int? {
      (try? FileManager.default.attributesOfItem(atPath: path))?[.systemFileNumber] as? Int
    }
    listener.stateUpdateHandler = { state in
      switch state {
      case .ready:
        // First of all, or one that ends right now would leave its file.
        number.setValue(numberThere())
        // Made open to all, which only the folder's mode keeps from the others until now.
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)
      case let .failed(error):
        logger.error("Listening on a socket file failed: \(error, privacy: .public)")
        continuation.finish()
      default:
        break
      }
    }
    watch.setEventHandler {
      if number.value != nil, numberThere() == nil { continuation.finish() }
    }
    listener.newConnectionHandler = { connection in
      connection.start(queue: queue)
      Task {
        let limit = Task {
          try await clock.sleep(for: arrivalTime)
          connection.cancel()
        }
        let request = await request(on: connection)
        limit.cancel()
        switch request {
        case .incomplete:
          connection.cancel()
        case .invalid:
          answer(HTTPResponse(status: 400), on: connection)
        case let .complete(request):
          let call = LocalCall(request: request, answer: { answer($0, on: connection) }, hold: { hold(connection) })
          // Nobody listens any more.
          if case .terminated = continuation.yield(call) { connection.cancel() }
        }
      }
    }
    continuation.onTermination = { _ in
      listener.cancel()
      watch.cancel()
      if let made = number.value, made == numberThere() { try? FileManager.default.removeItem(atPath: path) }
    }
    watch.activate()
    listener.start(queue: queue)
    return calls
  }

  /// macOS lets an app open 256 files, and each call is one: many at once, or held for long, would leave none for the rest
  /// of Vortex.
  private static func makeRoom() {
    var limit = rlimit()
    guard getrlimit(RLIMIT_NOFILE, &limit) == 0, limit.rlim_cur < 1024 else { return }
    limit.rlim_cur = min(1024, limit.rlim_max)
    setrlimit(RLIMIT_NOFILE, &limit)
  }

  /// What comes on the connection, until it is a whole request or can't become one; incomplete when it ends before.
  private static func request(on connection: NWConnection) async -> HTTPRequest.Parsed {
    var data = Data()
    while true {
      let request = HTTPRequest.parse(data)
      guard request == .incomplete, let piece = await piece(on: connection) else { return request }
      data += piece
    }
  }

  /// The next bytes; nil once the other side has gone or the connection is closed.
  private static func piece(on connection: NWConnection) async -> Data? {
    await withCheckedContinuation { continuation in
      connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { data, _, _, _ in
        continuation.resume(returning: data)
      }
    }
  }

  private static func answer(_ response: HTTPResponse, on connection: NWConnection) {
    connection.send(content: response.serialized, completion: .contentProcessed { _ in connection.cancel() })
  }

  private static func hold(_ connection: NWConnection) -> LocalLine {
    let (closed, end) = AsyncStream.makeStream(of: Never.self)
    // The other side has nothing more to say: whatever comes now is its end.
    connection.receive(minimumIncompleteLength: 1, maximumLength: 1) { _, _, _, _ in
      connection.cancel()
      end.finish()
    }
    connection.send(content: Data("HTTP/1.1 200 OK\r\nConnection: close\r\n\r\n".utf8), completion: .contentProcessed { _ in })
    return LocalLine(
      send: { connection.send(content: Data("\($0)\n".utf8), completion: .contentProcessed { _ in }) },
      end: { connection.send(content: Data("\($0)\n".utf8), completion: .contentProcessed { _ in connection.cancel() }) },
      closed: { for await _ in closed {} },
      close: { connection.cancel() }
    )
  }

  private static let queue = DispatchQueue(label: "io.github.ortexisartem.vortex.local-socket")
}

private let logger = Logger(subsystem: "io.github.ortexisartem.vortex", category: "local-socket")
