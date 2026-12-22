import Foundation

/// What a chat has said that still matters at the notch.
struct ChatState: Equatable, Sendable, Identifiable {
  /// As its last event told.
  var chat: Chat
  var question: AskedQuestion?
  var wait: Wait?
  /// When the person last wrote in the chat itself.
  var wroteAt: Date?
  /// Its cards are numbered: the shell keeps one that was answered or ended silent, so what must come out again is
  /// another card.
  private var cardCount = 0

  var id: Chat.ID { chat.id }

  init(chat: Chat) {
    self.chat = chat
  }

  mutating func hear(_ kind: ChatEvent.Kind, at time: Date) {
    switch kind {
    case .opened, .named, .closed: break
    case .wrote:
      question = nil
      wait = nil
      wroteAt = time
    case .began:
      // Our answer has got through, also one that seemed lost. Any other turn leaves the question where it is.
      if question?.stage == .answering || question?.stage == .notSent { question = nil }
    case let .ended(turn):
      wait = nil
      if !turn.isAnswer {
        question = nil
      } else if let asked = turn.asked {
        ask(asked, recap: turn.recap)
      }
    case let .waits(prompt):
      wait(for: prompt, since: time)
    case .goesOn, .failed:
      wait = nil
    case .asleep:
      question?.isAnswerable = false
      wait = nil
    }
  }

  /// The same question again, as after a wake-up, is the same card: only the number the bridge knows it by changes.
  private mutating func ask(_ question: Question, recap: String?) {
    if self.question?.question.title == question.title, self.question?.question.answers == question.answers {
      self.question?.question = question
      self.question?.isAnswerable = true
    } else {
      self.question = AskedQuestion(card: newCard("question"), question: question, recap: recap)
    }
  }

  /// First the chat may say only that it waits, then what for: that is one wait. Any other prompt is another one.
  private mutating func wait(for prompt: Prompt, since time: Date) {
    if let known = wait?.prompt, known == .other || prompt == .other || known == prompt {
      if prompt != .other { wait?.prompt = prompt }
    } else {
      wait = Wait(card: newCard("wait"), prompt: prompt, since: time)
    }
  }

  /// Whether the chat took the answer a click gave it. Once the chat has gone on, the question is no longer this one.
  mutating func answered(_ card: String, isTaken: Bool) {
    guard var asked = question, asked.card == card else { return }
    question = nil
    guard !isTaken else { return }
    asked.card = newCard("question")
    asked.stage = .notSent
    question = asked
  }

  /// The person is done with this card, or its time is up. What it said may still hold in the chat.
  mutating func end(_ card: String) {
    if question?.card == card { question?.stage = .over }
    if wait?.card == card { wait?.isOver = true }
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
  /// False once the chat has slept: the question is still in it, but nobody there would hear the answer.
  var isAnswerable = true
  var stage = Stage.asked
}

/// What a chat stands still for, until the person answers in it.
struct Wait: Equatable, Sendable {
  let card: String
  var prompt: Prompt
  let since: Date
  /// The person has seen it, or its time is up: no card.
  var isOver = false
}

extension TurnEnd {
  /// The question it ends with: the box's, or without the box the answer's own last sentence, which only the chat can
  /// take an answer to.
  var asked: Question? {
    question ?? text.askedSentence.map { Question(number: 0, title: $0, answers: [], isBlocking: false) }
  }
}
