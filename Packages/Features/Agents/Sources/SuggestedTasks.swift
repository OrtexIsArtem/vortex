import Foundation
import VortexCore

/// What Claude suggested in the chat's last turn to do in a chat of its own, until the person's word or the next turn. The
/// app shows it with two buttons and tells nobody what became of it, but Claude takes the answer in words as well.
struct OfferedTask: Equatable, Sendable {
  /// Its card's id.
  var card: String
  let task: SuggestedTask
  /// The turn's number, by which the chat takes an answer; nil: it takes none.
  let number: Int?
  var stage = AskedQuestion.Stage.asked

  /// What a click says in the chat, by the button's place.
  var words: [String] {
    [
      String(localized: "Start the session “\(task.title)”.", bundle: .module),
      String(localized: "Do it here: “\(task.title)”.", bundle: .module),
    ]
  }

  /// `card`: the chat's own, with nothing on it but the way there.
  func offer(on card: NotchCard) -> NotchCard? {
    var card = card
    switch stage {
    case .answering, .over: return nil
    case .notSent:
      card.title = String(localized: "Couldn't send the answer", bundle: .module)
      card.text = task.title
    case .asked:
      card.title = task.title
      card.text = task.prompt.isEmpty ? nil : task.prompt.firstLines
      // What a click says stands on the card as it is.
      if number != nil, Ask.isPlain(task.title, upTo: NotchCard.longestTitle) {
        card.buttons += [
          NotchCard.Button(id: "0", title: String(localized: "Start session", bundle: .module), kind: .main),
          NotchCard.Button(id: "1", title: String(localized: "Do it here", bundle: .module), kind: .other),
        ]
      }
    }
    return card
  }
}
