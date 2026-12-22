import Foundation
import VortexCore

extension AgentsFeature.State {
  /// All that the feature asks at the notch, made anew from what the chats have said after every action: the one place
  /// where cards are written.
  var entry: NotchCards? {
    let cards = chats.flatMap { chat in [questionCard(of: chat), waitCard(of: chat)].compactMap { $0 } }
    return cards.isEmpty ? nil : NotchCards(cards: cards)
  }

  private func questionCard(of chat: ChatState) -> NotchCard? {
    guard let asked = chat.question else { return nil }
    var card = card(asked.card, of: chat, title: asked.question.title)
    if asked.question.isBlocking { card.life = .untilAnswered }
    switch asked.stage {
    case .answering, .over: return nil
    case .asked:
      card.text = asked.recap?.withoutMarkdown
      if asked.isAnswerable {
        let answers = asked.question.answers.enumerated().map { index, title in
          NotchCard.Button(id: "\(index)", title: title, kind: index == 0 ? .main : .other)
        }
        card.buttons.insert(contentsOf: answers, at: 0)
      }
    case .notSent:
      card.title = String(localized: "Couldn't send the answer", bundle: .module)
      card.text = asked.question.title
    }
    return card
  }

  private func waitCard(of chat: ChatState) -> NotchCard? {
    guard let wait = chat.wait, !wait.isOver else { return nil }
    var card = card(wait.card, of: chat, title: wait.prompt.title)
    card.text = wait.prompt.text
    if chat.chat.hasMod {
      card.life = .untilAnswered
    } else {
      // Nobody tells when he answers there: the card ends as he goes there.
      card.app = chat.chat.app
    }
    return card
  }

  /// A card of this chat with nothing on it but the way there.
  private func card(_ id: String, of chat: ChatState, title: String) -> NotchCard {
    NotchCard(
      id: id,
      sender: "Claude",
      topic: chat.chat.name,
      place: chat.chat.folder,
      title: title,
      buttons: chat.chat.wayThere.map { [NotchCard.Button(id: "open", title: $0, kind: .open)] } ?? [],
      app: app(showing: chat)
    )
  }

  /// The app that shows this chat itself while it is in front. From outside one can't see which chat it shows: most
  /// likely the one the person wrote to last, and as long as he has written to none, it may be any.
  private func app(showing chat: ChatState) -> String? {
    guard let app = chat.chat.app else { return nil }
    let last = chats.filter { $0.chat.app == app }.compactMap(\.wroteAt).max()
    return chat.wroteAt == last ? app : nil
  }
}

extension Prompt {
  /// What Claude wants, as a question or a word on what it waits for.
  fileprivate var title: String {
    switch self {
    case .command: String(localized: "Run a command?", bundle: .module)
    case let .file(path): String(localized: "Edit \((path as NSString).lastPathComponent)?", bundle: .module)
    case .page: String(localized: "Open a web page?", bundle: .module)
    case let .tool(name): String(localized: "Use \(name)?", bundle: .module)
    case .plan: String(localized: "The plan is ready", bundle: .module)
    case let .question(question, _): question
    case let .form(server, _, isSignIn: false): String(localized: "\(server) asks you to fill in a form", bundle: .module)
    case let .form(server, _, isSignIn: true): String(localized: "\(server) asks you to sign in", bundle: .module)
    case .other: String(localized: "Claude is waiting in the chat", bundle: .module)
    }
  }

  /// What one should know before going to the chat.
  fileprivate var text: String? {
    switch self {
    case let .command(command, reason): reason ?? command
    case let .page(address): address
    case let .plan(plan):
      plan.withoutMarkdown.split(whereSeparator: \.isNewline).prefix(3).joined(separator: "\n")
    case let .question(_, count): count > 1 ? String(localized: "\(count) questions", bundle: .module) : nil
    case let .form(_, message, _): message
    case .file, .tool, .other: nil
    }
  }
}

extension Chat {
  static let claudeAppID = "com.anthropic.claudefordesktop"

  /// The bundle id of the app it is in.
  var app: String? {
    switch home {
    case .claudeApp: Self.claudeAppID
    case let .app(app): app?.bundleID
    }
  }

  /// What the button says that leads to it: the Claude app opens the very chat, any other app only comes forward.
  fileprivate var wayThere: String? {
    switch home {
    case .claudeApp: String(localized: "Open chat", bundle: .module)
    case let .app(app): app.map { String(localized: "Open \($0.name)", bundle: .module) }
    }
  }
}
