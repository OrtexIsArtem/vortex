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
    /// What it waits for: a hook tells, a moment before or after the mod says that it waits.
    var prompt: Prompt?
  }

  /// The longest silent comes first.
  private var entries: [Entry] = []
  /// The processes with the mod, and those that are scripts.
  private var mods: Set<Int32> = []
  private var scripts: Set<Int32> = []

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
    if speaker.isInTheClaudeApp {
      entry.chat.home = .claudeApp
    } else if speaker.entry != nil {
      entry.chat.home = .app(speaker.app)
    }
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
    let isScript = switch speaker.entry {
    case nil: scripts.contains(speaker.pid)
    case "cli", "claude-vscode": false
    case "claude-desktop": !speaker.isInTheClaudeApp
    default: true
    }
    guard !isScript, speaker.isAttended != false else {
      scripts.insert(speaker.pid)
      return false
    }
    if isMod, speaker.isAttended == true { mods.insert(speaker.pid) }
    return switch speaker.entry {
    case nil: speaker.isAttended == true
    case "claude-vscode": mods.contains(speaker.pid)
    default: true
    }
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
  /// What a hook says the mod says better, but for a start, an end, an error and what a wait is for.
  mutating func hear(_ event: Message.Event) -> [ChatEvent.Kind] {
    // Without the mod nobody says that a wait is over: the next word shows it.
    var kinds: [ChatEvent.Kind] = []
    if isWaiting, !chat.hasMod {
      isWaiting = false
      kinds = [.goesOn]
    }
    switch event {
    case .hook(.starts):
      kinds += [.opened]
    case let .hook(.fails(failure)):
      kinds += [.failed(failure)]
    case let .hook(.ends(isOther)):
      life = isOther && chat.home == .claudeApp ? .asleep : .closed
      isWaiting = false
      kinds += [life == .asleep ? .asleep : .closed]
    case let .hook(.asks(prompt)):
      self.prompt = prompt
      if !chat.hasMod { isWaiting = true }
      if isWaiting { kinds += [.waits(prompt)] }
    case let .hook(.prompt(isPersons)):
      if !chat.hasMod { kinds += isPersons ? [.wrote, .began] : [.began] }
    case let .hook(.stops(turn)):
      if !chat.hasMod { kinds += [.ended(turn)] }

    case .mod(.wrote):
      kinds += [.wrote]
    case .mod(.turn):
      kinds += [.began]
    case .mod(.state(isWaiting: true)):
      isWaiting = true
      kinds += [.waits(prompt ?? .other)]
    case .mod(.state(isWaiting: false)):
      if isWaiting { kinds += [.goesOn] }
      (isWaiting, prompt) = (false, nil)
    case let .mod(.ends(turn)):
      (isWaiting, prompt) = (false, nil)
      kinds += [.ended(turn)]
    case .mod(.answered):
      break
    }
    return kinds
  }
}
