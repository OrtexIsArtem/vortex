import Foundation
import VortexPlatform

/// The chats that have spoken: who of them is heard, and what their messages mean for the feature (contracts.md). It has
/// no clock and does nothing by itself.
struct ChatBook {
  /// Something Claude Code has asked the person.
  fileprivate struct Asked {
    var ask: Ask
    /// When it came.
    var at: Date
    /// Its hook waits for the click.
    var isHeld = false

    /// Nil: only the chat can answer it.
    var number: Int? { ask.request?.number }
  }

  fileprivate struct Entry {
    enum Life { case open, asleep, closed }

    var chat: Chat
    var pid: Int32
    var life = Life.open
    /// Which of all words was its last.
    var lastWord = 0
    var isWaiting = false
    // With the mod its word says when, and a hook's, a moment before or after it, what.
    /// The oldest first, twenty at most.
    var asked: [Asked] = []
    /// The request that the wait began with was answered here, so the wait's end ends no other.
    var isAnswered = false
    /// The wait as it was last told.
    var told: ChatEvent.Kind?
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
  /// How many words have come: what `claude` lists may be older than a chat's last one.
  private(set) var words = 0

  /// What a message means, nothing when nobody sits there; and the number of what it asks, if that can be answered here.
  /// `app`: the one it speaks from, if that runs now.
  mutating func hear(_ message: Message, app: AppInfo?) -> (events: [ChatEvent], number: Int?) {
    let speaker = message.speaker
    let isMod = if case .mod = message.event { true } else { false }
    guard hears(speaker, isMod: isMod) else { return ([], nil) }
    let index = entries.firstIndex { $0.chat.id == message.chat }
    // What a process still says after its chat has ended there comes too late.
    if let index, entries[index].life != .open, entries[index].pid == speaker.pid, message.event != .hook(.starts) { return ([], nil) }

    var entry = index.map { entries.remove(at: $0) }
      ?? Entry(chat: Chat(id: message.chat, folder: message.folder, home: .app(nil), hasMod: false), pid: speaker.pid)
    // The chat goes on in another process: what the last one asked is over for it.
    var kinds = entry.pid == speaker.pid ? [] : entry.stopWaiting()
    entry.pid = speaker.pid
    entry.life = .open
    words += 1
    entry.lastWord = words
    entry.chat.hasMod = mods.contains(speaker.pid)
    // A hook's folder may be one that Claude went into.
    if isMod { entry.chat.folder = message.folder }
    entry.chat.home = speaker.isInTheClaudeApp ? .claudeApp : .app(app)
    kinds += entry.hear(message.event)
    let number: Int? = if case .hook(.asks) = message.event { entry.asked.last?.number } else { nil }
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
    return (events, number)
  }

  // MARK: - What can be answered here

  /// The requests whose hooks wait. One that isn't here any more is over, however it ended.
  var held: Set<Int> {
    Set(entries.flatMap(\.asked).filter(\.isHeld).compactMap(\.number))
  }

  /// A hook comes to wait for the click. The first one keeps the place, and what is over nobody waits for.
  mutating func hold(_ number: Int) -> (isHeld: Bool, events: [ChatEvent]) {
    guard !held.contains(number), let events = change(number, { $0.isHeld = true }) else { return (false, []) }
    return (true, events)
  }

  /// The hook has looked where the file of its request lies.
  mutating func lies(_ number: Int, at found: String) -> [ChatEvent] {
    change(number) { $0.ask.lies(at: found) } ?? []
  }

  /// Nil: it is over.
  private mutating func change(_ number: Int, _ change: (inout Asked) -> Void) -> [ChatEvent]? {
    for index in entries.indices {
      guard let place = entries[index].asked.firstIndex(where: { $0.number == number }) else { continue }
      change(&entries[index].asked[place])
      return news(of: index)
    }
    return nil
  }

  /// Its hook has waited for a while, and the chat hasn't said that it waits too. Claude Code may ask only once every hook has
  /// ended: so this one goes, and only the chat can answer what it asks within the next second.
  mutating func letGo(_ number: Int, at time: Date) {
    for index in entries.indices where !entries[index].isWaiting {
      guard let place = entries[index].asked.firstIndex(where: { $0.number == number }) else { continue }
      entries[index].asked[place].ask.request = nil
      entries[index].asked[place].at = time + 1
    }
  }

  /// What the hook has to print. Nil: its chat doesn't show this request, or no longer, or it has no such answer.
  mutating func decide(_ number: Int, _ decision: Decision) -> (answer: String, events: [ChatEvent])? {
    guard let index = entries.firstIndex(where: { $0.shown?.number == number }),
          let answer = entries[index].asked[0].ask.answer(decision)
    else { return nil }
    entries[index].asked.removeFirst()
    entries[index].isAnswered = true
    // That the chat goes on it says itself, but nothing tells that it waits for the next one.
    return (answer, entries[index].asked.isEmpty ? [] : news(of: index))
  }

  private mutating func news(of index: Int) -> [ChatEvent] {
    entries[index].news().map { ChatEvent(chat: entries[index].chat, kind: $0) }
  }

  // MARK: - Who is heard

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

  /// A chat that has spoken and is open, as it is now, and the process it spoke from.
  func chat(_ id: Chat.ID) -> (chat: Chat, pid: Int32)? {
    entries.first { $0.chat.id == id && $0.life == .open }.map { ($0.chat, $0.pid) }
  }

  /// Whether a chat has said something, or has ended, after that many words.
  func hasSpoken(_ id: Chat.ID, since words: Int) -> Bool {
    entries.contains { $0.chat.id == id && $0.lastWord > words }
  }

  /// One that has waited since before Vortex came: it says no more of that than when it is over.
  mutating func waitsAlready(_ chat: Chat, pid: Int32) {
    guard self.chat(chat.id) == nil else { return }
    entries.removeAll { $0.chat.id == chat.id }
    entries.append(Entry(chat: chat, pid: pid, isWaiting: true, told: .waits(.other)))
  }

  /// A process is gone, maybe without a word.
  mutating func processEnded(_ pid: Int32) -> [ChatEvent] {
    mods.remove(pid)
    scripts.remove(pid)
    words += 1
    return entries.indices.filter { entries[$0].pid == pid && entries[$0].life == .open }.flatMap { index in
      entries[index].lastWord = words
      return entries[index].hear(.hook(.ends(isOther: true))).map { ChatEvent(chat: entries[index].chat, kind: $0) }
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
  /// The request that the chat waits for, once it can be answered here: the oldest, one at a time.
  var shown: Request? {
    guard isWaiting, let first = asked.first, first.isHeld, first.ask.path == nil else { return nil }
    return first.ask.request
  }

  /// The wait, unless it was told as it is.
  mutating func news() -> [ChatEvent.Kind] {
    guard isWaiting else { return [] }
    let wait = ChatEvent.Kind.waits(asked.first?.ask.prompt ?? .other, shown)
    defer { told = wait }
    return wait == told ? [] : [wait]
  }

  /// All that was asked is over.
  mutating func stopWaiting() -> [ChatEvent.Kind] {
    defer { (isWaiting, asked, isAnswered, told) = (false, [], false, nil) }
    return isWaiting ? [.goesOn] : []
  }

  /// The mod says most things better than a hook, as it knows who wrote and when a wait is over. Its words come in their
  /// order; a hook's may overtake them.
  mutating func hear(_ event: Message.Event) -> [ChatEvent.Kind] {
    // Without the mod nobody says that a wait is over: the next word shows it.
    var kinds = chat.hasMod ? [] : stopWaiting()
    switch event {
    case .hook(.starts):
      kinds += [.opened]
    case let .hook(.fails(failure)):
      if chat.hasMod, !hasFailed { self.failure = failure } else { kinds += [.failed(failure)] }
      hasFailed = false
    case let .hook(.ends(isOther)):
      life = isOther && chat.home == .claudeApp ? .asleep : .closed
      _ = stopWaiting()
      kinds += [life == .asleep ? .asleep : .closed]
    case .hook(.asks(var ask, let time)):
      if chat.hasMod {
        // Never the same again, also not after Vortex has started anew: a hook from before would get the next one's answer.
        ask.request?.number = .random(in: 1...Int.max)
      } else {
        // Nobody would say that it is over.
        ask.request = nil
        isWaiting = true
      }
      asked = asked.suffix(19) + [ChatBook.Asked(ask: ask, at: time)]
      kinds += news()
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
      let isOver = self.isWaiting && !isWaiting
      // The end of a wait ends the request that it began with. A change ends what was asked before it as well, by 0.05 s to
      // be sure, and nothing else: its word may come after the next request.
      if isOver, !isAnswered, !asked.isEmpty { asked.removeFirst() }
      asked.removeAll { $0.at < time - 0.05 }
      self.isWaiting = isWaiting
      if isOver {
        (isAnswered, told) = (false, nil)
        kinds += [.goesOn]
      }
      kinds += news()
    // Neither ends a wait: an agent in the background waits on.
    case var .mod(.ends(turn)):
      turn.runningAgents = max(turn.runningAgents, runningAgents)
      runningAgents = 0
      kinds += [.ended(turn)]
    case .mod(.fails):
      if let failure { kinds += [.failed(failure)] }
      hasFailed = failure == nil
      failure = nil
    case let .mod(.mayAsk(question)):
      kinds += [.mayAsk(question)]
    case let .mod(.measured(measure)):
      kinds += [.measured(measure)]
    case .mod(.answered):
      break
    }
    return kinds
  }
}
