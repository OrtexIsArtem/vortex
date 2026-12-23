import ComposableArchitecture
import Foundation
import os
import VortexPlatform

/// One time of listening at the socket file: what the chats say becomes events, and a click goes down the line that its
/// chat holds open, or that the hook of its request waits at.
actor LiveBridge {
  private let connection: LiveConnection
  @Dependency(\.appsClient) private var apps
  @Dependency(\.claudeCodeClient) private var claude
  @Dependency(\.continuousClock) private var clock
  @Dependency(\.date.now) private var now
  @Dependency(\.localSocketClient) private var socket

  private let began: Date
  private let (events, feature) = AsyncStream.makeStream(of: ChatEvent.self)
  /// Asks for the names of the chats that have none: one look at a time, and one more when it is asked for meanwhile.
  private let (looks, look) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))
  private var book = ChatBook()
  /// What takes clicks to a process.
  private var lines: [Int32: LocalLine] = [:]
  /// The hooks that wait for a click, by the numbers of their requests.
  private var hooks: [Int: LocalLine] = [:]
  /// The processes whose end is waited for.
  private var watched: Set<Int32> = []
  /// Clicks on their way, by question: the chat says what became of them.
  private var clicks: [Chat.ID: [Int: AsyncStream<Bool>.Continuation]] = [:]

  init(_ connection: LiveConnection) {
    @Dependency(\.date.now) var now
    self.connection = connection
    began = now
  }

  /// Listens for as long as the stream is read.
  nonisolated func listen() -> AsyncStream<ChatEvent> {
    let listening = Task { await takeCalls() }
    feature.onTermination = { _ in listening.cancel() }
    return events
  }

  private func takeCalls() async {
    defer { feature.finish() }
    await withDiscardingTaskGroup { group in
      group.addTask {
        for await _ in self.looks { await self.findNames() }
      }
      do {
        while true {
          for await call in try socket.calls(connection.socket) { await take(call, in: &group) }
          // The listener failed, or its file was taken away, maybe with the plugin's.
          try await clock.sleep(for: .seconds(5))
          await connection.refresh()
        }
      } catch is CancellationError {
      } catch {
        logger.error("Listening to Claude Code failed: \(error, privacy: .public)")
      }
      group.cancelAll()
    }
  }

  /// One call after another.
  private func take(_ call: LocalCall, in group: inout DiscardingTaskGroup) async {
    let time = now
    let (path, headers) = (call.request.path, call.request.headers)
    // Its program is asked for before the answer: the process of a chat that ends waits for nothing else.
    let speaker = Speaker(headers, program: headers["x-pid"].flatMap { Int32($0) }.flatMap(claude.program))
    if path == "/answers", book.hears(speaker, isMod: true) {
      let line = hold(call, in: &group) { await self.forget($0, of: speaker.pid) }
      lines.updateValue(line, forKey: speaker.pid)?.close()
    } else if path.hasPrefix("/wait/"), let number = Int(path.dropFirst(6)), case let (true, events) = book.hold(number) {
      hooks[number] = hold(call, in: &group)
      tell(events)
      group.addTask { await self.letGo(number) }
    } else if path.hasPrefix("/place/"), let number = Int(path.dropFirst(7)) {
      call.answer(HTTPResponse(status: 200))
      tell(book.lies(number, at: String(decoding: call.request.body, as: UTF8.self)))
    } else if let message = Message(call.request, from: speaker, at: time) {
      await hear(message, call)
    } else {
      call.answer(HTTPResponse(status: 200))
    }
    if speaker.pid > 0, watched.insert(speaker.pid).inserted {
      group.addTask {
        await self.claude.ended(speaker.pid)
        await self.processEnded(speaker.pid)
      }
    }
  }

  /// Claude Code waits for no word but a permission's, whose hook gets the number of its request and the file to look at, or
  /// nothing. The rest is answered at once: which apps run only the main thread knows.
  private func hear(_ message: Message, _ call: LocalCall) async {
    let ask: Ask? = if case let .hook(.asks(ask, _)) = message.event { ask } else { nil }
    if ask == nil { call.answer(HTTPResponse(status: 200)) }
    if case let .mod(.answered(question, isSent)) = message.event {
      if let click = clicks[message.chat]?[question] {
        click.yield(isSent)
      } else if isSent, let chat = book.chat(message.chat)?.chat {
        // Nobody waits for it any more, but the chat has the answer and works on it.
        tell([.tookWords, .began].map { ChatEvent(chat: chat, kind: $0) })
      }
    }
    let running = await apps.running()
    let (events, number) = book.hear(message, running: running)
    if let ask {
      let words = number.map { ["\($0)", ask.path].compactMap { $0 }.joined(separator: "\n") } ?? ""
      call.answer(HTTPResponse(status: 200, body: Data(words.utf8)))
    }
    tell(events)
  }

  private func hold(
    _ call: LocalCall, in group: inout DiscardingTaskGroup, forget: @escaping @Sendable (LocalLine) async -> Void = { _ in }
  ) -> LocalLine {
    let line = call.hold()
    group.addTask {
      await line.closed()
      // It may be the listening that ends: a chat opens a new line only once it finds this one gone, and a hook would wait on.
      line.close()
      await forget(line)
    }
    return line
  }

  /// After each change of the book: a hook whose request is over, however it ended, waits no longer.
  private func tell(_ events: [ChatEvent]) {
    let held = book.held
    for (number, line) in hooks where !held.contains(number) {
      hooks[number] = nil
      line.close()
    }
    for event in events {
      feature.yield(event)
      switch event.kind {
      case .ended, .waits, .failed:
        if event.chat.name == nil { look.yield() }
      default:
        break
      }
    }
  }

  private func processEnded(_ pid: Int32) {
    watched.remove(pid)
    lines.removeValue(forKey: pid)?.close()
    tell(book.processEnded(pid))
  }

  private func forget(_ line: LocalLine, of pid: Int32) {
    if lines[pid]?.id == line.id { lines[pid] = nil }
  }

  /// In plan and auto mode Claude Code may ask only once every hook has ended: one whose chat doesn't wait within 2 s goes.
  private func letGo(_ number: Int) async {
    try? await clock.sleep(for: .seconds(2))
    book.letGo(number, at: now)
    tell([])
  }

  /// The click's answer goes to the hook of the very request that was shown. That it gets through nobody says: the chat
  /// goes on, or it doesn't.
  func decide(_ number: Int, _ decision: Decision) {
    guard let (answer, events) = book.decide(number, decision) else { return }
    hooks.removeValue(forKey: number)?.end(answer)
    tell(events)
  }

  /// Sends an answer down its chat's line, and waits for the chat's word on it for 2 s.
  func answer(_ chat: Chat.ID, _ question: Int, _ decision: Decision) async -> Bool {
    let said: [String: Any]? = switch decision {
    case let .option(index): ["answer": index]
    case let .words(text): ["text": text]
    case .allow, .deny: nil
    }
    guard let said, let pid = book.chat(chat)?.pid, let line = lines[pid] else { return false }
    let (words, word) = AsyncStream.makeStream(of: Bool.self)
    clicks[chat, default: [:]][question] = word
    line.send(Ask.json(said.merging(["chat": chat, "question": question]) { $1 }))
    let patience = Task {
      try await clock.sleep(for: .seconds(2))
      word.finish()
    }
    let isSent = await words.first { _ in true }
    patience.cancel()
    clicks[chat]?[question] = nil
    return isSent == true
  }

  // MARK: - What `claude` lists

  func openChats() async -> [OpenChat]? {
    guard let (copy, chats) = await listed() else { return nil }
    let cameAt = await connection.plugin(in: copy)?.first?.cameAt ?? .distantFuture
    return chats.compactMap { listed in
      guard listed.kind != "background", let pid = listed.pid, !book.scripts.contains(pid), let id = Chat.id(listed.sessionId)
      else { return nil }
      let spoke = book.chat(id)?.chat
      var chat = spoke ?? Chat(
        id: id, folder: Chat.folder(of: listed.cwd),
        home: Speaker.isTheClaudeApps(claude.program(pid)) ? .claudeApp : .app(apps.hosting(pid)), hasMod: book.mods.contains(pid)
      )
      chat.name = chat.name ?? Chat.name(listed.name, in: listed.cwd)
      // One that came with the plugin and before this Vortex is only silent so far.
      let startedAt = Date(timeIntervalSince1970: listed.startedAt / 1000)
      let isHeard = spoke != nil || chat.hasMod || cameAt < startedAt && startedAt < began
      let status = OpenChat.Status(listed.status, waitingFor: listed.waitingFor)
      if isHeard, status == .waiting { book.waitsAlready(chat, pid: pid) }
      return OpenChat(chat: chat, status: status, isHeard: isHeard)
    }
  }

  private func findNames() async {
    for chat in await listed()?.chats ?? [] {
      if let id = Chat.id(chat.sessionId), let name = Chat.name(chat.name, in: chat.cwd) { tell(book.name(id, name)) }
    }
  }

  private func listed() async -> (copy: URL, chats: [ListedChat])? {
    guard let copy = try? await connection.copy(),
          let chats = await claude.answer(of: copy, to: .chats, as: [ListedChat].self)
    else { return nil }
    return (copy, chats)
  }
}

/// One chat of `claude agents --json`.
private struct ListedChat: Decodable {
  /// `background`: such a one says that nobody sits there, so it is never heard.
  var kind: String?
  /// Only while its process lives.
  var pid: Int32?
  var sessionId: String?
  var cwd: String
  var name: String?
  var status: String?
  var waitingFor: String?
  /// In milliseconds since 1970.
  var startedAt: Double
}

private let logger = Logger(subsystem: "io.github.ortexisartem.vortex", category: "agents")
