import Foundation
import VortexCore
import VortexPlatform

extension AgentsFeature.State {
  /// The line of finished tasks, one for all chats.
  static let doneLine = "done"
  static let exampleCard = "example"

  /// All that the feature asks and tells at the notch, made anew from what the chats have said after every action: the
  /// one place where cards and lines are written.
  func entry(at now: Moment) -> NotchCards? {
    guard isRunning else { return nil }
    let asked = chats.flatMap { chat in
      cards(of: chat).map { withLimits($0, context: chat.measure.context, at: now.date) }
    }
    // Not named `cards`: Xcode 26's compiler takes the call above for it.
    let all = asked + [calledCard(at: now)].compactMap { $0 }
    // The word at a threshold waits for the one that says more.
    let ofLimits = usedUpLine(at: now.date) ?? limitLine(at: now.date)
    let lines = chats.compactMap { errorLine(of: $0) } + [doneLine, ofLimits].compactMap { $0 }
    return all.isEmpty && lines.isEmpty ? nil : NotchCards(cards: all, lines: lines)
  }

  // MARK: Cards

  /// What a chat asks.
  func cards(of chat: ChatState) -> [NotchCard] {
    let cards: [NotchCard?] = [questionCard(of: chat)] + taskCards(of: chat) + [guessCard(of: chat)] + waitCards(of: chat)
      + [errorCard(of: chat)]
    return cards.compactMap { $0 }
  }

  /// What matters most of it: that is where its row among the chats leads.
  func firstCard(of chat: ChatState) -> NotchCard? {
    errorCard(of: chat) ?? waitCards(of: chat).first ?? guessCard(of: chat) ?? questionCard(of: chat)
      ?? taskCards(of: chat).first
  }

  private func calledCard(at now: Moment) -> NotchCard? {
    switch called {
    case .example: withLimits(exampleCard, at: now.date)
    case .chats: withLimits(chatsCard(at: now), showsResets: true, at: now.date)
    case nil: nil
    }
  }

  private func questionCard(of chat: ChatState) -> NotchCard? {
    guard let asked = chat.question else { return nil }
    let title = asked.question.title.withoutPairsOfMarks
    var card = card(asked.card, of: chat, title: title)
    if asked.question.isBlocking, asked.isAnswerable { card.life = .untilAnswered }
    switch asked.stage {
    case .answering, .over: return nil
    case .asked:
      card.text = asked.recap?.withoutMarkdown
      if asked.isAnswerable {
        let answers = asked.question.answers.enumerated().map { index, answer in
          NotchCard.Button(id: "\(index)", title: answer.withoutPairsOfMarks, kind: index == 0 ? .main : .other)
        }
        card.buttons = answers + (asked.takesWords ? [ownWords(isAlone: answers.isEmpty)] : []) + card.buttons
      }
    case .notSent:
      card.title = String(localized: "Couldn't send the answer", bundle: .module)
      card.text = title
      card.draft = asked.words
    }
    return card
  }

  private func taskCards(of chat: ChatState) -> [NotchCard] {
    chat.tasks.compactMap { $0.offer(on: card($0.card, of: chat, title: "")) }
  }

  /// One for each question that Claude asks together, as long as it isn't answered; one for anything else.
  private func waitCards(of chat: ChatState) -> [NotchCard] {
    guard let wait = chat.wait else { return [] }
    let title = wait.request?.title ?? wait.prompt.title, questions = wait.request?.questions ?? []
    func card(_ id: String, _ title: String) -> NotchCard {
      var card = self.card(id, of: chat, title: title)
      if chat.chat.hasMod {
        card.life = .untilAnswered
      } else {
        // Nobody tells when he answers there: the card ends as he goes there.
        card.app = chat.chat.app
      }
      return card
    }
    switch wait.stage {
    case .answering, .over: return []
    case .asked:
      return wait.cards.enumerated().filter { wait.answers[$0.offset] == nil }.map { place, id in
        var card = card(id, title)
        if questions.indices.contains(place) {
          offer(questions[place], on: &card)
        } else if let request = wait.request {
          offer(request, on: &card)
        } else {
          card.text = wait.prompt.text
        }
        return card
      }
    case .notSent:
      var card = card(wait.cards[0], String(localized: "Couldn't send the answer", bundle: .module))
      card.text = questions.count > 1 ? wait.prompt.text : title
      let words = wait.answers.sorted { $0.key < $1.key }.compactMap(\.value.words)
      card.draft = words.isEmpty ? nil : words.joined(separator: "\n")
      return [card]
    }
  }

  /// A click on an option answers it or, where it takes several, only ticks it; "Other…" takes his own words.
  private func offer(_ question: Request.Question, on card: inout NotchCard) {
    card.title = question.title.withoutPairsOfMarks
    card.rows = question.options.enumerated().map { index, option in
      NotchCard.Row(
        id: "\(index)", title: option.title.withoutPairsOfMarks, detail: option.text?.withoutPairsOfMarks, sample: option.sample
      )
    }
    card.takesSeveral = question.takesSeveral
    card.buttons.append(ownWords(isAlone: false))
    if question.takesSeveral {
      card.buttons.append(NotchCard.Button(id: "answer", title: String(localized: "Answer", bundle: .module), kind: .main))
    }
  }

  /// All that is asked for a permission, and what the person can say to it: Deny, and Allow where all of it stands there.
  private func offer(_ request: Request, on card: inout NotchCard) {
    let isPlan = if case .plan = request.prompt { true } else { false }
    let refusal = isPlan ? String(localized: "Reject", bundle: .module) : String(localized: "Deny", bundle: .module)
    card.buttons.insert(NotchCard.Button(id: "deny", title: refusal, kind: .other), at: 0)
    guard let lines = request.lines else {
      card.text = request.prompt.text
      return
    }
    var box = NotchCard.Box(lines: lines)
    card.text = request.prompt.reasonAbove
    if request.prompt == .app(.letIntoFolder), lines.isEmpty {
      card.text = String(localized: "You choose the folder after that.", bundle: .module)
    }
    if case .command = request.prompt {
      let hints = CommandHint.all(in: lines.map(\.text).joined(separator: "\n"))
      if !hints.isEmpty { box.warning = hints.map(\.title).joined(separator: " · ") }
    }
    card.box = lines.isEmpty ? nil : box
    card.buttons.insert(NotchCard.Button(id: "allow", title: String(localized: "Allow", bundle: .module), kind: .main), at: 1)
  }

  /// In front the app shows its question itself.
  private func guessCard(of chat: ChatState) -> NotchCard? {
    guard let guess = chat.guess, !guess.isOver else { return nil }
    var card = card(guess.card, of: chat, title: String(localized: "Claude may be waiting in the chat", bundle: .module))
    card.text = switch guess.question {
    case let .site(name): String(localized: "Opens \(name)", bundle: .module)
    case let .folder(name): String(localized: "A new chat in the folder \(name)", bundle: .module)
    case let .task(title): title
    }
    card.app = ClaudeFinder.appID
    return card
  }

  private func errorCard(of chat: ChatState) -> NotchCard? {
    guard let failed = chat.failure, failed.stage == .mark else { return nil }
    var card = card(failed.card, of: chat, title: failed.failure.title)
    card.isProblem = true
    card.startsInMark = true
    return card
  }

  /// How a question looks, for one who has just connected Claude Code: it answers nobody.
  private var exampleCard: NotchCard {
    NotchCard(
      id: Self.exampleCard,
      sender: "Claude",
      topic: String(localized: "Example", bundle: .module),
      title: String(localized: "Push two commits?", bundle: .module),
      text: String(localized: "The tests pass, everything is ready", bundle: .module),
      buttons: [
        NotchCard.Button(id: "0", title: String(localized: "Yes, push", bundle: .module), kind: .main),
        NotchCard.Button(id: "1", title: String(localized: "Not yet", bundle: .module), kind: .other),
        ownWords(isAlone: false),
      ],
      isCalledFor: true
    )
  }

  /// The answer in the person's own words: one more beside Claude's, or the only one there is.
  private func ownWords(isAlone: Bool) -> NotchCard.Button {
    let title = isAlone ? String(localized: "Answer…", bundle: .module) : String(localized: "Other…", bundle: .module)
    return NotchCard.Button(id: "write", title: title, kind: .write)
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

  // MARK: Lines

  /// A used-up limit has a line of its own, one for all chats (LimitCards.swift).
  private func errorLine(of chat: ChatState) -> NotchLine? {
    guard let failed = chat.failure, failed.stage == .line, failed.failure != .limit else { return nil }
    return NotchLine(
      id: failed.card, title: failed.failure.title, text: chat.chat.title, staysFor: .seconds(10), priority: 3,
      app: app(showing: chat)
    )
  }

  /// One chat, or how many have finished since the line last passed.
  private var doneLine: NotchLine? {
    let done = chats.filter { $0.finished != nil }
    guard let chat = done.first, let work = chat.finished else { return nil }
    var line = NotchLine(id: Self.doneLine, title: "", staysFor: .seconds(3), priority: 1)
    if done.count > 1 {
      line.title = String(localized: "Done: \(done.count) chats", bundle: .module)
    } else {
      line.title = String(localized: "Done in \(work.duration.text)", bundle: .module) + " · " + chat.chat.title
      line.text = work.recap?.firstSentence
      line.app = app(showing: chat)
    }
    return line
  }

  /// The app that shows this chat itself while it is in front. From outside one can't see which chat it shows: most
  /// likely the one the person wrote to last. As long as he has written to none it may be any that is open there, so only
  /// one that is alone is the one.
  func app(showing chat: ChatState) -> String? {
    guard let app = chat.chat.app else { return nil }
    let there = chats.filter { $0.chat.app == app }
    if let last = there.compactMap(\.wroteAt).max() { return chat.wroteAt == last ? app : nil }
    let isAlone = there.count == 1 && open?.contains { $0.chat.app == app && $0.chat.id != chat.id } != true
    return isAlone ? app : nil
  }
}

extension Request {
  /// To write a file whole is to make a new one, or to put it in another's place.
  fileprivate var title: String {
    guard case let .write(name) = prompt, let isNew else { return prompt.title }
    return isNew ? String(localized: "Create \(name)?", bundle: .module) : String(localized: "Replace \(name)?", bundle: .module)
  }
}

extension Prompt {
  /// What Claude wants, as a question or a word on what it waits for.
  fileprivate var title: String {
    switch self {
    case .command: String(localized: "Run a command?", bundle: .module)
    case let .file(name): String(localized: "Edit \(name)?", bundle: .module)
    case let .read(name): String(localized: "Read \(name)?", bundle: .module)
    case let .write(name): String(localized: "Write \(name)?", bundle: .module)
    case .page: String(localized: "Open a web page?", bundle: .module)
    case .search: String(localized: "Search the web?", bundle: .module)
    case let .tool(name): String(localized: "Use \(name)?", bundle: .module)
    case .app(.letIntoFolder): String(localized: "Let Claude into a folder?", bundle: .module)
    case .app(.moveChat): String(localized: "Move the chat to another folder?", bundle: .module)
    case .app(.archiveChat): String(localized: "Archive a chat?", bundle: .module)
    case .app(.deleteChats): String(localized: "Delete chats?", bundle: .module)
    case .app(.stopChat): String(localized: "Stop another chat?", bundle: .module)
    case .plan: String(localized: "The plan is ready", bundle: .module)
    case let .question(question, _): question.withoutPairsOfMarks
    case let .form(server, _, isSignIn: false): String(localized: "\(server) asks you to fill in a form", bundle: .module)
    case let .form(server, _, isSignIn: true): String(localized: "\(server) asks you to sign in", bundle: .module)
    case .other: String(localized: "Claude is waiting in the chat", bundle: .module)
    }
  }

  /// What one should know before going to the chat.
  fileprivate var text: String? {
    switch self {
    case let .command(command, reason): reason ?? command
    case let .page(text), let .search(text): text
    case let .plan(plan): plan.heading
    case let .question(_, count): count > 1 ? String(localized: "\(count) questions", bundle: .module) : nil
    case let .form(_, message, _): message
    case .file, .read, .write, .tool, .app, .other: nil
    }
  }
}

extension Failure {
  /// What stopped Claude, said as what to do about it where something can be done.
  var title: String {
    switch self {
    case .overloaded: String(localized: "Claude stopped: its servers are overloaded", bundle: .module)
    case .signIn: String(localized: "Claude stopped: sign in again", bundle: .module)
    case .payment: String(localized: "Claude stopped: a payment problem", bundle: .module)
    case .limit: String(localized: "Claude stopped: the limit is used up", bundle: .module)
    case .other: String(localized: "Claude stopped: an error", bundle: .module)
    }
  }
}

extension Duration {
  /// In the language Vortex speaks, whatever the Mac's region: "12 min", "1 hr 2 min"; under a minute "42 sec".
  var text: String {
    formatted(
      UnitsFormatStyle(
        allowedUnits: self < .seconds(60) ? [.seconds] : [.hours, .minutes],
        width: .condensedAbbreviated,
        fractionalPart: .hide(rounded: .down)
      )
      .locale(Locale(identifier: Bundle.module.preferredLocalizations.first ?? "en"))
    )
  }
}

extension Chat {
  /// What one calls it: its name, or its folder as long as it has none.
  var title: String { name ?? folder }

  /// The bundle id of the app it is in.
  var app: String? {
    switch home {
    case .claudeApp: ClaudeFinder.appID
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
