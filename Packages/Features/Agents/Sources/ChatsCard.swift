import Foundation
import VortexCore

/// Claude's chats, on the card the person calls for: who waits for him, who works and who is done.
extension AgentsFeature.State {
  static let chatsCard = "chats"

  func chatsCard(at now: Moment) -> NotchCard {
    let heard = chats.compactMap { chat -> ListedChat? in
      // One at rest is forgotten in time; one that waits or works stands there for as long as it does.
      if case .rests = chat.doing, now.date.timeIntervalSince(chat.lastEvent) >= 12 * 3600 { return nil }
      return ListedChat(chat: chat.chat, doing: chat.doing, lastEvent: chat.lastEvent, card: firstCard(of: chat)?.id)
    }
    // Those that `claude` lists and nobody has heard: what they do is known, but not since when.
    let unheard = (open ?? []).filter { chats[id: $0.chat.id] == nil }.map { found in
      ListedChat(chat: found.chat, doing: found.doing, lastEvent: .distantPast)
    }
    let listed = (heard + unheard).sorted { ($0.rank, $1.lastEvent) < ($1.rank, $0.lastEvent) }
    var card = NotchCard(id: Self.chatsCard, sender: "Claude", title: String(localized: "Chats", bundle: .module), isCalledFor: true)
    card.rows = listed.prefix(6).map { $0.row(at: now) }
    // Until `claude` has answered nobody knows.
    if listed.isEmpty, open != nil { card.title = String(localized: "No open chats", bundle: .module) }
    if listed.count > 6 { card.text = String(localized: "and \(listed.count - 6) more", bundle: .module) }
    return card
  }
}

private struct ListedChat {
  var chat: Chat
  var doing: Doing
  var lastEvent: Date
  /// Its card at the notch: a click brings that out, not the chat.
  var card: String?

  /// Who needs the person stands first, then who works.
  var rank: Int {
    if card != nil { return 0 }
    switch doing {
    case .waits: return 0
    case .works: return 1
    case .rests: return 2
    }
  }

  func row(at now: Moment) -> NotchCard.Row {
    NotchCard.Row(
      id: chat.id, title: chat.title, text: chat.name == nil ? nil : chat.folder, note: doing.note(at: now), opens: card,
      isButton: card != nil || chat.app != nil
    )
  }
}

/// What a chat does; since when only if Vortex has heard it.
private enum Doing {
  case waits(since: Duration?), works(since: Duration?), rests(EndedTurn?)

  /// Under a minute the word alone says enough.
  func note(at now: Moment) -> String? {
    func age(_ since: Duration?) -> String? {
      since.map { now.awake - $0 }.flatMap { $0 < .seconds(60) ? nil : $0.text }
    }
    switch self {
    case let .waits(since):
      return age(since).map { String(localized: "waits \($0)", bundle: .module) } ?? String(localized: "waits", bundle: .module)
    case let .works(since):
      return age(since).map { String(localized: "works \($0)", bundle: .module) } ?? String(localized: "works", bundle: .module)
    case let .rests(turn?):
      let time = turn.at.formatted(date: .omitted, time: .shortened)
      return turn.isAnswer
        ? String(localized: "done at \(time)", bundle: .module) : String(localized: "stopped at \(time)", bundle: .module)
    case .rests(nil): return nil
    }
  }
}

extension ChatState {
  /// A question the person has seen and left alone holds nothing up, unless Claude said so; nor does one that nobody
  /// there would hear the answer to.
  fileprivate var doing: Doing {
    if let wait { return .waits(since: wait.since) }
    if let question, question.isAnswerable, question.stage != .over || question.question.isBlocking {
      return .waits(since: question.since)
    }
    return worksSince.map { .works(since: $0) } ?? .rests(lastTurn)
  }
}

extension OpenChat {
  fileprivate var doing: Doing {
    switch status {
    case .waiting: .waits(since: nil)
    case .working: .works(since: nil)
    case .idle, nil: .rests(nil)
    }
  }
}
