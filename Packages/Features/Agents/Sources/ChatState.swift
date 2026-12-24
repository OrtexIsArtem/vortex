import Foundation
import VortexCore

/// What a chat has said that still matters at the notch. How long something lasts is counted while the Mac is awake
/// (`Moment.awake`); a date is the wall's.
struct ChatState: Equatable, Sendable, Identifiable {
  /// As its last event told.
  var chat: Chat
  var question: AskedQuestion?
  var tasks: [OfferedTask] = []
  var wait: Wait?
  var guess: Guess?
  var failure: FailedTurn?
  /// Since when it works: from its first turn on, whoever began it, until one ends with none of its agents left.
  var worksSince: Duration?
  /// How the last of its turns ended.
  var lastTurn: EndedTurn?
  /// Work the notch has yet to tell of.
  var finished: FinishedWork?
  /// What its last answer told of the account's limits, and how full it is itself.
  var measure = Measure()
  /// When the person last wrote in the chat itself.
  var wroteAt: Date?
  /// When something last happened in it: neither its name nor its falling asleep counts.
  private(set) var lastEvent: Date
  /// Its cards are numbered: the shell keeps one that was answered or ended silent, so what must come out again is
  /// another card.
  private(set) var cardCount: Int

  var id: Chat.ID { chat.id }

  init(chat: Chat, at time: Moment, cardCount: Int) {
    self.chat = chat
    lastEvent = time.date
    self.cardCount = cardCount
  }

  /// `tells` says which finished work is news.
  mutating func hear(_ kind: ChatEvent.Kind, at time: Moment, tells: AgentsSettings.FinishedTasks) {
    switch kind {
    case .named, .asleep, .mayAsk, .measured: break
    default: lastEvent = time.date
    }
    switch kind {
    case .opened, .named, .closed: break
    case var .measured(measure):
      measure.context = measure.context ?? self.measure.context
      self.measure = measure
    case .wrote:
      question = nil
      tasks = []
      failure = nil
      finished = nil
      wroteAt = time.date
      // An old terminal doesn't tell that Esc has stopped the last turn.
      if !chat.hasMod { worksSince = nil }
    case let .took(number):
      if let place = tasks.firstIndex(where: { $0.task.number == number }) { taskTaken(at: place) } else { question?.words = nil }
    case .began:
      // Our answer has got through, also one that seemed lost. Any other turn leaves the question where it is. Of words he
      // wrote only the chat's own word counts: a turn that began by itself mustn't take them along.
      if question?.words == nil, question?.stage == .answering || question?.stage == .notSent { question = nil }
      failure = nil
      worksSince = worksSince ?? time.awake
    case let .ended(turn):
      failure = nil
      lastTurn = EndedTurn(at: time.date, isAnswer: turn.isAnswer)
      if !turn.isAnswer {
        question = nil
      } else if let asked = turn.asked {
        let takesWords = turn.number != nil && NotchCard.canShow(asked.title, upTo: NotchCard.longestTitle)
        ask(asked, recap: turn.recap, takesWords: takesWords, since: time.awake)
      } else if let number = turn.number {
        question?.question.number = number
      }
      if !turn.tasks.isEmpty { tasks = turn.tasks.map { OfferedTask(card: newCard("task"), task: $0) } }
      guard turn.runningAgents == 0, let since = worksSince else { return }
      worksSince = nil
      let duration = time.awake - since
      if turn.isAnswer, turn.asked == nil, turn.tasks.isEmpty, tells.includes(duration) {
        finished = FinishedWork(duration: duration, recap: turn.recap)
      }
    case let .waits(prompt):
      wait(for: prompt, since: time.awake)
    case let .asks(request):
      wait(for: request.prompt, request, since: time.awake)
    case .goesOn:
      wait = nil
    case let .mayAsk(question):
      if guess?.question != question { guess = question.map { Guess(card: newCard("guess"), question: $0) } }
    case let .failed(failure):
      worksSince = nil
      lastTurn = EndedTurn(at: time.date, isAnswer: false)
      if self.failure?.failure != failure { self.failure = FailedTurn(card: newCard("failed"), failure: failure) }
    case .asleep:
      question?.isAnswerable = false
      for place in tasks.indices { tasks[place].isAnswerable = false }
      wait = nil
      guess = nil
      worksSince = nil
    }
  }

  /// The same question again, as after a wake-up, is the same card, with what the box says now and the number the bridge
  /// knows it by now.
  private mutating func ask(_ question: Question, recap: String?, takesWords: Bool, since time: Duration) {
    if self.question?.question.title == question.title, self.question?.question.answers == question.answers {
      self.question?.question = question
      self.question?.recap = recap
      self.question?.isAnswerable = true
    } else {
      self.question = AskedQuestion(card: newCard("question"), question: question, recap: recap, since: time)
    }
    self.question?.takesWords = takesWords
  }

  /// First the chat may say only that it waits, then what for, and last that it can be answered here: that is one wait.
  /// Another prompt is another one, and so is another request, whatever it says: a click on a card answers what it shows.
  private mutating func wait(for prompt: Prompt, _ request: Request? = nil, since time: Duration) {
    let isSame = wait.map { known in
      known.request.map { $0.number == request?.number }
        ?? (known.prompt == .other || prompt == .other || known.prompt == prompt)
    }
    if isSame == true {
      if prompt != .other { wait?.prompt = prompt }
      wait?.request = request
    } else {
      wait = Wait(prompt: prompt, request: request, since: time)
    }
    let count = max(request?.questions.count ?? 1, 1)
    while wait?.cards.count ?? count < count {
      let card = newCard("wait")
      wait?.cards.append(card)
    }
  }

  /// An old terminal tells neither that Esc has stopped a turn nor that "Yes" was pressed: `claude`, asked which chats
  /// are open, knows both.
  mutating func putRight(_ status: OpenChat.Status) {
    guard !chat.hasMod else { return }
    if status != .waiting { wait = nil }
    if status == .idle { worksSince = nil }
  }

  /// Whether the chat took the answer a click gave it. Once the chat has gone on, the question is no longer this one.
  mutating func answered(_ card: String, isTaken: Bool) {
    if let place = tasks.firstIndex(where: { $0.card == card }) {
      if isTaken { taskTaken(at: place) } else { (tasks[place].card, tasks[place].stage) = (newCard("task"), .notSent) }
    }
    guard var asked = question, asked.card == card else { return }
    question = nil
    guard !isTaken else { return }
    asked.card = newCard("question")
    asked.stage = .notSent
    question = asked
  }

  /// The chat has his answer to this task. It was said as his words, so the question from before is over too.
  private mutating func taskTaken(at place: Int) {
    tasks.remove(at: place)
    question = nil
  }

  /// The line of an error has passed unopened: the mark stays, unless the person has seen the error in its own app.
  mutating func errorPassed(_ card: String, isSeen: Bool) {
    guard let failure, failure.card == card, failure.stage == .line else { return }
    self.failure?.stage = isSeen ? .over : .mark
  }

  /// The person is done with this card, or its time is up. What it said may still hold in the chat.
  mutating func end(_ card: String) {
    if question?.card == card { question?.stage = .over }
    tasks.removeAll { $0.card == card }
    // Claude takes no half of the answers, so its other questions wait here no longer either.
    if wait?.cards.contains(card) == true { wait?.stage = .over }
    if guess?.card == card { guess?.isOver = true }
    if failure?.card == card { failure?.stage = .over }
  }

  /// Nobody says whether an answer got through: that the chat still waits for this very request shows that it didn't.
  mutating func waitTimedOut(_ card: String) {
    guard var wait, wait.cards.contains(card) else { return }
    wait.cards = [newCard("wait")]
    wait.stage = .notSent
    self.wait = wait
  }

  private mutating func newCard(_ kind: String) -> String {
    cardCount += 1
    return "\(id)/\(kind)-\(cardCount)"
  }
}

extension Chat {
  /// The chat a card belongs to: the card's id begins with the chat's.
  static func id(ofCard card: String) -> ID { String(card.prefix { $0 != "/" }) }
}

/// A question at the end of an answer, from that turn on until the person's word.
struct AskedQuestion: Equatable, Sendable {
  enum Stage: Equatable, Sendable {
    /// Its card waits for the person.
    case asked
    /// A click has answered it, and the chat hasn't taken the answer yet.
    case answering
    /// The chat didn't take the answer: the card says so.
    case notSent
    /// The person has seen it, or its time is up: no card.
    case over
  }

  /// Its card's id.
  var card: String
  var question: Question
  var recap: String?
  let since: Duration
  /// False once the chat has slept: the question is still in it, but nobody there would hear the answer.
  var isAnswerable = true
  /// The person's own words can answer it: its chat takes them, and all of it stands on the card.
  var takesWords = false
  var stage = Stage.asked
  /// What he has answered in his own words, until the chat has them.
  var words: String?
}

/// What a chat stands still for, until the person answers in it or at the notch.
struct Wait: Equatable, Sendable {
  /// A card for each question that Claude asks together, in their order; one for anything else.
  var cards: [String] = []
  var prompt: Prompt
  /// Nil: only the chat can answer it.
  var request: Request?
  let since: Duration
  var stage = AskedQuestion.Stage.asked
  /// What the person has answered so far, by the question's place: its card is gone.
  var answers: [Int: Answer] = [:]
}

/// The Claude app takes long with something: maybe it asks about it.
struct Guess: Equatable, Sendable {
  let card: String
  let question: AppsQuestion
  /// The person has seen it, or its time is up: no card.
  var isOver = false
}

/// A turn that ended with an error, until the chat goes on.
struct FailedTurn: Equatable, Sendable {
  enum Stage: Equatable, Sendable {
    /// It is told as news.
    case line
    /// The news has passed: only the mark is left of it, and the card one calls back from there.
    case mark
    case over
  }

  /// Its line's id, then its card's.
  let card: String
  let failure: Failure
  var stage = Stage.line
}

struct EndedTurn: Equatable, Sendable {
  var at: Date
  /// False: the person or an error stopped it.
  var isAnswer: Bool
}

struct FinishedWork: Equatable, Sendable {
  var duration: Duration
  var recap: String?
}

extension TurnEnd {
  /// The question it ends with: the box's, or without the box the answer's own last sentence, for which nothing is proposed.
  var asked: Question? {
    question ?? text.askedSentence.map { Question(number: number ?? 0, title: $0, answers: [], isBlocking: false) }
  }
}
