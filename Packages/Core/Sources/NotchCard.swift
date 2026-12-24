import ComposableArchitecture
import Foundation

/// A question a feature asks the person at the closed notch: a card with buttons that grows out of it. The feature
/// writes it to its own entry of `@Shared(.notchCards)` and takes it back once no answer is needed. The shell alone
/// decides when, where and how many show, draws them, and sends back what the person did (`NotchCardClient`).
///
/// An id taken back and written again is a new request; a card changed under the same id changes in place. One that was
/// answered or ended stays silent until it is taken back: to ask again, its feature gives the request another id.
public struct NotchCard: Equatable, Sendable, Identifiable {
  public struct Button: Equatable, Sendable, Identifiable {
    public enum Kind: String, Equatable, Sendable {
      /// The white answer, at the right; one at most.
      case main
      /// Any other answer, left of the main one.
      case other
      /// The answer in the person's own words, one at most: a click brings a line to write in, and what he sends comes as
      /// `.wrote`. White with no answer to choose; otherwise a bare word.
      case write
      /// Goes where the question waits, as "Open chat"; it answers nothing and stands at the left. Without a main answer it is
      /// the white one at the right, but not under rows.
      case open
    }

    public var id: String
    public var title: String
    public var kind: Kind

    public init(id: String, title: String, kind: Kind) {
      self.id = id
      self.title = title
      self.kind = kind
    }
  }

  /// How much of something is used, as a limit: a title, a thin bar and a percentage at the card's bottom.
  public struct Meter: Equatable, Sendable, Identifiable {
    public var id: String
    public var title: String
    /// 0…1; nil while it isn't known: a dash and no bar.
    public var value: Double?
    /// Grey, after the percentage, as "Resets at 16:27". Meters with notes stand one under another.
    public var note: String?

    public init(id: String, title: String, value: Double? = nil, note: String? = nil) {
      self.id = id
      self.title = title
      self.value = value
      self.note = note
    }
  }

  /// What is asked, word for word, in a frame under the text; a long one scrolls. The main button answers only once the
  /// end of it has been in sight.
  public struct Box: Equatable, Sendable {
    public struct Line: Equatable, Sendable {
      /// `place`: where what is asked really leads, which it doesn't say itself.
      public enum Kind: Equatable, Sendable { case plain, removed, added, place }

      public var text: String
      public var kind: Kind

      public init(text: String, kind: Kind = .plain) {
        self.text = text
        self.kind = kind
      }
    }

    public var lines: [Line]
    /// Beside a yellow triangle under the frame, as "Deletes files": the main button isn't white then.
    public var warning: String?

    public init(lines: [Line], warning: String? = nil) {
      self.lines = lines
      self.warning = warning
    }
  }

  /// One of several things to choose from, as a chat in a list or an answer: full width, at least 44 pt. A click sends
  /// `.pressed(card:button:)` with its id, or, with `opens`, brings out another card; where the card `takesSeveral`, it
  /// only sets the row's tick or takes it away.
  public struct Row: Equatable, Sendable, Identifiable {
    public var id: String
    public var title: String
    /// Grey, after the title.
    public var text: String?
    /// Grey, under the title: what an option means. Never cut on a card that asks.
    public var detail: String?
    /// Grey, at the right, as "waits 3 min".
    public var note: String?
    /// What this answer would look like, line by line, as a layout drawn in letters: a frame under the rows shows that of the
    /// row under the pointer, and the first one's until then.
    public var sample: [String]
    /// The id of another card of this feature: the click brings that one out instead.
    public var opens: String?
    /// False: there is nowhere to go from it, it only says what it says.
    public var isButton: Bool

    public init(
      id: String, title: String, text: String? = nil, detail: String? = nil, note: String? = nil, sample: [String] = [],
      opens: String? = nil, isButton: Bool = true
    ) {
      self.id = id
      self.title = title
      self.text = text
      self.detail = detail
      self.note = note
      self.sample = sample
      self.opens = opens
      self.isButton = isButton
    }
  }

  /// How long the request waits for the person.
  public enum Life: Equatable, Sendable {
    /// Work stands still until the answer: only its feature takes it back.
    case untilAnswered
    /// Ends as `app` comes to the front, or after an hour at the Mac.
    case untilSeen
  }

  /// What is asked must stand there whole where a click answers it. So on a card with an answer a title up to so many
  /// letters is never cut, nor is the title of a button or a row up to so many. Longer ones may lose their end.
  public static let longestTitle = 600
  public static let longestAnswer = 60

  /// Unique within its feature. A card written anew under the id of one taken back is another one: the words the person had
  /// written there are lost.
  public var id: String
  /// Who asks, as "Claude".
  public var sender: String
  /// What it is about, as the chat's name; cut at its end when there is no room.
  public var topic: String?
  /// Where it is, as the project's folder; never cut.
  public var place: String?
  /// The question itself.
  public var title: String
  public var text: String?
  public var box: Box?
  /// Under the question, above the buttons; on a card with rows `text` stands under them, as "and 3 more". Six fit, more
  /// scroll.
  public var rows: [Row]
  /// Several rows may be chosen: each has a tick, and the main button, grey until there is one, sends them as `.chose`. The
  /// person's own words go the same way, along with what is ticked.
  public var takesSeveral: Bool
  public var buttons: [Button]
  /// Words of the person's own that didn't get through (`NotchCardAnswer.wrote`): they stand on this card for him to copy.
  /// Nil again: they did after all.
  public var draft: String?
  public var meters: [Meter]
  /// Said beside the meters, as "as of 14:05".
  public var metersNote: String?
  /// The bundle id of the app that shows this question itself while it is in front.
  public var app: String?
  public var life: Life
  /// Something went wrong: the mark at the notch has "!".
  public var isProblem: Bool
  /// It only lights the mark: nothing comes out by itself.
  public var startsInMark: Bool
  /// The person asked for this card just now. It comes out at once, alone, whatever holds others back, over the
  /// onboarding too; Vortex's window closes for it, and what was out folds. New requests wait until it has gone. It
  /// stays 20 s, stops under the pointer, goes 3 s after it, and never into the mark: time, Hide, Vortex opening or an
  /// alarm send `.ended`. Taken back by its feature it goes at once, also under the pointer.
  public var isCalledFor: Bool

  public init(
    id: String,
    sender: String,
    topic: String? = nil,
    place: String? = nil,
    title: String,
    text: String? = nil,
    box: Box? = nil,
    rows: [Row] = [],
    takesSeveral: Bool = false,
    buttons: [Button] = [],
    draft: String? = nil,
    meters: [Meter] = [],
    metersNote: String? = nil,
    app: String? = nil,
    life: Life = .untilSeen,
    isProblem: Bool = false,
    startsInMark: Bool = false,
    isCalledFor: Bool = false
  ) {
    self.id = id
    self.sender = sender
    self.topic = topic
    self.place = place
    self.title = title
    self.text = text
    self.box = box
    self.rows = rows
    self.takesSeveral = takesSeveral
    self.buttons = buttons
    self.draft = draft
    self.meters = meters
    self.metersNote = metersNote
    self.app = app
    self.life = life
    self.isProblem = isProblem
    self.startsInMark = startsInMark
    self.isCalledFor = isCalledFor
  }
}

/// News that passes at the closed notch by itself, as "Done in 12 min": one or two rows and no buttons.
///
/// Rewritten under the same id it shows the new text; one that already ended comes again only with a changed text.
public struct NotchLine: Equatable, Sendable, Identifiable {
  /// Unique within its feature.
  public var id: String
  public var title: String
  public var text: String?
  public var staysFor: Duration
  /// The higher shows first.
  public var priority: Int
  /// The bundle id of the app that tells this itself: the line doesn't show while it is in front.
  public var app: String?

  public init(id: String, title: String, text: String? = nil, staysFor: Duration, priority: Int = 0, app: String? = nil) {
    self.id = id
    self.title = title
    self.text = text
    self.staysFor = staysFor
    self.priority = priority
    self.app = app
  }
}

/// Everything one feature asks and tells at the closed notch.
public struct NotchCards: Equatable, Sendable {
  public var cards: [NotchCard]
  public var lines: [NotchLine]

  public init(cards: [NotchCard] = [], lines: [NotchLine] = []) {
    self.cards = cards
    self.lines = lines
  }
}

extension SharedReaderKey where Self == InMemoryKey<[FeatureID: NotchCards]>.Default {
  /// What features ask and tell at the closed notch, keyed by feature id. A feature writes only its own entry, from its
  /// reducer: `state.$cards.withLock { $0[Self.id] = … }`; `nil` takes all of it back.
  public static var notchCards: Self {
    Self[.inMemory("notchCards"), default: [:]]
  }
}

/// What became of a feature's card or line.
public enum NotchCardAnswer: Equatable, Sendable {
  case pressed(card: String, button: String)
  /// The person's own words, never empty: they end the card as a press does. His alone: keep them out of files and logs.
  case wrote(card: String, text: String)
  /// The rows ticked on a card that takes several, in the card's order, and the person's own words, if he wrote any; never
  /// neither. It ends the card as a press does.
  case chose(card: String, rows: [String], text: String?)
  /// The card stopped waiting unanswered: the person hid it a second time, or its life ended, for one that was only to be
  /// seen also by `open`, right after its `.pressed`.
  case ended(card: String)
  /// A click on a line.
  case lineOpened(String)
  /// The line went: it was shown, or got too old to show; or it `isSeen`, as its own app was in front.
  case lineEnded(String, isSeen: Bool = false)
  /// The person pointed at the feature's ear or clicked it. Only a feature without a tab hears of it: any other ear opens
  /// its tab.
  case earPressed
}

/// Brings the person's answers from the shell, which draws the cards, to the feature that asked: feature stores are not
/// children of the shell's store.
@DependencyClient
public struct NotchCardClient: Sendable {
  /// The answers to the feature's cards and lines from the call on. One sent while nobody listens is lost.
  public var answers: @Sendable (_ feature: FeatureID) -> AsyncStream<NotchCardAnswer> = { _ in .finished }
  /// The shell's alone.
  public var send: @Sendable (_ answer: NotchCardAnswer, _ feature: FeatureID) async -> Void
}

extension NotchCardClient: DependencyKey {
  public static let liveValue = NotchCardClient(
    answers: { feature in NotchCardChannel.shared.answers(for: feature) },
    send: { answer, feature in NotchCardChannel.shared.send(answer, to: feature) }
  )

  public static let testValue = NotchCardClient()
}

extension DependencyValues {
  public var notchCardClient: NotchCardClient {
    get { self[NotchCardClient.self] }
    set { self[NotchCardClient.self] = newValue }
  }
}

/// Every listener of a feature gets each of its answers from the moment it listens; nothing waits for a listener that
/// isn't there.
final class NotchCardChannel: Sendable {
  static let shared = NotchCardChannel()

  private let listeners = LockIsolated<[FeatureID: [UUID: AsyncStream<NotchCardAnswer>.Continuation]]>([:])

  func send(_ answer: NotchCardAnswer, to feature: FeatureID) {
    for listener in listeners.value[feature, default: [:]].values {
      listener.yield(answer)
    }
  }

  func answers(for feature: FeatureID) -> AsyncStream<NotchCardAnswer> {
    let (stream, continuation) = AsyncStream.makeStream(of: NotchCardAnswer.self)
    let id = UUID()
    continuation.onTermination = { [listeners] _ in
      listeners.withValue { _ = $0[feature]?.removeValue(forKey: id) }
    }
    listeners.withValue { $0[feature, default: [:]][id] = continuation }
    return stream
  }
}
