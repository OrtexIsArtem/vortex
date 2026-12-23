import ComposableArchitecture
import Foundation
import os
import VortexPlatform

/// One time of listening at the socket file: what the chats say becomes events, and a click goes down the line that its
/// chat holds open.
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

  /// One call after another, each answered at once: Claude Code never waits for what comes of it.
  private func take(_ call: LocalCall, in group: inout DiscardingTaskGroup) async {
    let time = now
    let headers = call.request.headers
    let opensLine = call.request.path == "/answers"
    // Its program is asked for before the answer: the process of a chat that ends waits for nothing else.
    let program = headers["x-pid"].flatMap { Int32($0) }.flatMap(claude.program)
    if !opensLine { call.answer(HTTPResponse(status: 200)) }
    let speaker = await Speaker(headers, program: program, runningApps: apps.running())
    if speaker.pid > 0, watched.insert(speaker.pid).inserted {
      group.addTask {
        await self.claude.ended(speaker.pid)
        await self.processEnded(speaker.pid)
      }
    }
    if opensLine {
      guard book.hears(speaker, isMod: true) else { return call.answer(HTTPResponse(status: 200)) }
      let line = call.hold()
      lines.updateValue(line, forKey: speaker.pid)?.close()
      group.addTask {
        await line.closed()
        // It may be the listening that ends: the chat opens a new line only once it finds this one gone.
        line.close()
        await self.forget(line, of: speaker.pid)
      }
    } else if let message = Message(call.request, from: speaker, at: time) {
      if case let .mod(.answered(question, isSent)) = message.event { clicks[message.chat]?[question]?.yield(isSent) }
      tell(book.hear(message))
    }
  }

  private func tell(_ events: [ChatEvent]) {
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

  /// Sends a click down its chat's line, and waits for the chat's word on it for 2 s.
  func answer(_ chat: Chat.ID, _ question: Int, _ index: Int) async -> Bool {
    guard let pid = book.chat(chat)?.pid, let line = lines[pid] else { return false }
    let (words, word) = AsyncStream.makeStream(of: Bool.self)
    clicks[chat, default: [:]][question] = word
    line.send(#"{"chat":"\#(chat)","question":\#(question),"answer":\#(index)}"#)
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
      // The id goes into a link.
      guard listed.kind != "background", let pid = listed.pid, !book.scripts.contains(pid),
            let id = listed.sessionId, UUID(uuidString: id) != nil
      else { return nil }
      let spoke = book.chat(id)?.chat
      var chat = spoke ?? Chat(
        id: id, folder: Chat.folder(of: listed.cwd),
        home: Speaker.isTheClaudeApps(claude.program(pid)) ? .claudeApp : .app(apps.hosting(pid)), hasMod: book.mods.contains(pid)
      )
      chat.name = chat.name ?? Chat.name(listed.name, in: listed.cwd)
      // One that came with the plugin and before this Vortex is only silent so far.
      let startedAt = Date(timeIntervalSince1970: listed.startedAt / 1000)
      return OpenChat(
        chat: chat, status: OpenChat.Status(listed.status, waitingFor: listed.waitingFor),
        isHeard: spoke != nil || chat.hasMod || cameAt < startedAt && startedAt < began
      )
    }
  }

  private func findNames() async {
    for chat in await listed()?.chats ?? [] {
      if let id = chat.sessionId, let name = Chat.name(chat.name, in: chat.cwd) { tell(book.name(id, name)) }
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
