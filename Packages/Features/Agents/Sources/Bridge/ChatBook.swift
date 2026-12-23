import Foundation

/// The chats that have spoken: who of them is heard, and what their messages mean for the feature (contracts.md). It has
/// no clock and does nothing by itself.
struct ChatBook {
  fileprivate struct Entry {
    enum Life { case open, asleep, closed }

    var chat: Chat
    var pid: Int32
    var life = Life.open
    var isWaiting = false
    // With the mod its word says when, and a hook's, a moment before or after it, what.
    /// What Claude Code has asked the person and when, the oldest first, twenty at most.
    var asked: [(prompt: Prompt, at: Date)] = []
    var failure: Failure?
    /// The mod has said that the turn failed, and no hook how.
    var hasFailed = false
    var runningAgents = 0
  }

  /// The longest silent comes first.
  private var entries: [Entry] = []
  /// The processes with the mod, and those that are scripts.
  private(set) var mods: Set<Int32> = []
  private(set) var scripts: Set<Int32> = []

  /// What a message means; nothing when nobody sits there.
  mutating func hear(_ message: Message) -> [ChatEvent] {
    let speaker = message.speaker
    let isMod = if case .mod = message.event { true } else { false }
    guard hears(speaker, isMod: isMod) else { return [] }
    let index = entries.firstIndex { $0.chat.id == message.chat }
    // What a process still says after its chat has ended there comes too late.
    if let index, entries[index].life != .open, entries[index].pid == speaker.pid, message.event != .hook(.starts) { return [] }

    var entry = index.map { entries.remove(at: $0) }
      ?? Entry(chat: Chat(id: message.chat, folder: message.folder, home: .app(nil), hasMod: false), pid: speaker.pid)
    entry.pid = speaker.pid
    entry.life = .open
    entry.chat.hasMod = mods.contains(speaker.pid)
    // A hook's folder may be one that Claude went into.
    if isMod { entry.chat.folder = message.folder }
    entry.chat.home = speaker.isInTheClaudeApp ? .claudeApp : .app(speaker.app)
    var kinds = entry.hear(message.event)
    if let name = message.name, name != entry.chat.name {
      entry.chat.name = name
      if kinds.isEmpty { kinds = [.named] }
    }
    entries.append(entry)
    var events = kinds.map { ChatEvent(chat: entry.chat, kind: $0) }
    // More would be a program gone wild.
    if entries.count > 50 {
      let gone = entries.remove(at: entries.firstIndex { $0.life == .closed } ?? 0)
      events.insert(ChatEvent(chat: gone.chat, kind: .closed), at: 0)
    }
    return events
  }

  /// Whether a person's chat speaks, and not a script. Every message teaches who has the mod and who is a script.
  mutating func hears(_ speaker: Speaker, isMod: Bool) -> Bool {
    let isPersons = switch speaker.entry {
    case "cli", "claude-vscode": speaker.isAttended != false
    case "claude-desktop": speaker.isAttended != false && speaker.isInTheClaudeApp
    default: false
    }
    guard isPersons else {
      scripts.insert(speaker.pid)
      return false
    }
    if isMod, mods.insert(speaker.pid).inserted {
      for index in entries.indices where entries[index].pid == speaker.pid { entries[index].chat.hasMod = true }
    }
    // An old script inside a chat of VS Code looks like the chat, but has no mod.
    return speaker.entry != "claude-vscode" || mods.contains(speaker.pid)
  }

  /// A chat that has spoken, as it is now, and the process it spoke from.
  func chat(_ id: Chat.ID) -> (chat: Chat, pid: Int32)? {
    entries.first { $0.chat.id == id }.map { ($0.chat, $0.pid) }
  }

  /// A process is gone, maybe without a word.
  mutating func processEnded(_ pid: Int32) -> [ChatEvent] {
    mods.remove(pid)
    scripts.remove(pid)
    return entries.indices.filter { entries[$0].pid == pid && entries[$0].life == .open }.flatMap { index in
      entries[index].hear(.hook(.ends(isOther: true))).map { ChatEvent(chat: entries[index].chat, kind: $0) }
    }
  }

  /// The name that Claude Code found for a chat by itself.
  mutating func name(_ id: Chat.ID, _ name: String) -> [ChatEvent] {
    guard let index = entries.firstIndex(where: { $0.chat.id == id }), entries[index].chat.name != name else { return [] }
    entries[index].chat.name = name
    return [ChatEvent(chat: entries[index].chat, kind: .named)]
  }
}

extension ChatBook.Entry {
  private var wait: ChatEvent.Kind { .waits(asked.first?.prompt ?? .other) }

  /// The mod says most things better than a hook, as it knows who wrote and when a wait is over. Its words come in their
  /// order; a hook's may overtake them.
  mutating func hear(_ event: Message.Event) -> [ChatEvent.Kind] {
    // Without the mod nobody says that a wait is over: the next word shows it.
    var kinds: [ChatEvent.Kind] = []
    if isWaiting, !chat.hasMod {
      (isWaiting, asked) = (false, [])
      kinds = [.goesOn]
    }
    switch event {
    case .hook(.starts):
      kinds += [.opened]
    case let .hook(.fails(failure)):
      if chat.hasMod, !hasFailed { self.failure = failure } else { kinds += [.failed(failure)] }
      hasFailed = false
    case let .hook(.ends(isOther)):
      life = isOther && chat.home == .claudeApp ? .asleep : .closed
      (isWaiting, asked) = (false, [])
      kinds += [life == .asleep ? .asleep : .closed]
    case let .hook(.asks(prompt, time)):
      asked = asked.suffix(19) + [(prompt, time)]
      if !chat.hasMod { isWaiting = true }
      if isWaiting, asked.count == 1 { kinds += [wait] }
    case let .hook(.prompt(isPersons)):
      if !chat.hasMod { kinds += isPersons ? [.wrote, .began] : [.began] }
    case let .hook(.stops(turn)):
      // The mod doesn't know of a workflow's.
      runningAgents = turn.runningAgents
      if !chat.hasMod { kinds += [.ended(turn)] }

    case .mod(.wrote):
      kinds += [.wrote]
    case .mod(.turn):
      kinds += [.began]
    case let .mod(.state(isWaiting, time)):
      // The end of a wait ends the request that it showed. A change ends what was asked before it as well, by 0.05 s to be
      // sure, and nothing else: its word may come after the next request.
      if self.isWaiting, !isWaiting, !asked.isEmpty { asked.removeFirst() }
      asked.removeAll { $0.at < time - 0.05 }
      if isWaiting { kinds += [wait] } else if self.isWaiting { kinds += [.goesOn] }
      self.isWaiting = isWaiting
    case var .mod(.ends(turn)):
      turn.runningAgents = max(turn.runningAgents, runningAgents)
      runningAgents = 0
      kinds += [.ended(turn)]
      // The feature takes a wait for over with the turn, but an agent in the background waits on.
      if isWaiting, turn.runningAgents > 0 { kinds += [wait] } else { isWaiting = false }
    case .mod(.fails):
      if let failure { kinds += [.failed(failure)] }
      hasFailed = failure == nil
      (isWaiting, failure) = (false, nil)
    case let .mod(.measured(measure)):
      kinds += [.measured(measure)]
    case .mod(.answered):
      break
    }
    return kinds
  }
}
