import SwiftUI
import VortexCore
import VortexPlatform

/// How a card and a line of news move at the notch. The black goes first and what it says follows, row after row, carried
/// down by its edge; on the way back what it says goes first. So no word is ever cut by the edge or outside it.
///
/// Only transforms, opacities, blurs and the outline's path move: everything has its place from the first frame on. With
/// Reduce Motion all of it fades, in the same order.
enum CardMotion {
  /// The black drops out of the notch, a little too far, and settles.
  static let drop = Spring(response: 0.28, dampingRatio: 0.76)
  /// How far below its place the edge of the highest card may go on the way.
  static let overshoot: CGFloat = 16

  /// The black goes back into the notch as soon as its rows have gone.
  static func back(isAnswered: Bool) -> Animation {
    .spring(homeward).delay(isAnswered ? joy : 0.05)
  }

  /// The answer just given goes there a little ahead of the black, which starts a frame early by itself while it still moves
  /// from something else.
  static let home = Animation.spring(homeward).delay(joy - 0.03)
  private static let homeward = Spring(response: 0.26, dampingRatio: 1)

  /// Another request, or other words: the edge and the rows that stay move as one, up only once the old words have gone,
  /// and down a little quicker, to be there before the lowest words of the highest card.
  /// One soon after another adds to it: two springs of the same delay SwiftUI would merge, and drop the second one's.
  static func turn(isLower: Bool, isAnswered: Bool) -> Animation {
    .interpolatingSpring(Spring(response: isLower ? 0.3 : 0.27, dampingRatio: 0.9))
      .delay((isLower ? 0.05 : 0) + (isAnswered ? hold : 0))
  }

  /// The black where it doesn't come out of a notch.
  static func fade(isOut: Bool, isAnswered: Bool) -> Animation {
    isOut ? .easeOut(duration: 0.12) : .easeIn(duration: 0.14).delay(0.08 + (isAnswered ? joy : 0))
  }

  // MARK: Rows

  static let row = Spring(response: 0.3, dampingRatio: 1)
  /// How far a row comes down with the edge, and what blurs it on the way.
  static let rowTravel: CGFloat = 10
  static let rowBlur: CGFloat = 3
  static let rowOut = Animation.easeOut(duration: 0.08)

  /// When the `turn`th row from the top starts: the black is there by then.
  static func rowDelay(_ turn: Int) -> Double { 0.07 + 0.03 * Double(turn) }
  /// At a turn the new words start so much sooner, over the last of the old ones: the card is hardly ever empty.
  static let wordsLead = 0.04

  static func rowIn(_ turn: Int, after delay: Double = 0) -> Animation {
    .spring(row).delay(delay + rowDelay(turn))
  }

  /// A row comes in its turn and goes at once, but for the one with the answer just given.
  static func row(_ turn: Int, isIn: Bool, holds: Bool, after wait: Double) -> Animation {
    isIn ? rowIn(turn, after: wait) : holds ? answerOut(after: wait) : rowOut
  }

  /// The one who waits comes last: on a card once there is a button to climb on, in the notch once that has closed.
  static let climbDelay = 0.16
  static let peekDelay = 0.1
  /// Its way to the middle of another button.
  static func across(after wait: Double) -> Animation { .easeInOut(duration: 0.15).delay(wait + 0.05) }
  /// The bar of a limit runs up to its value as its row comes.
  static let meter = Animation.spring(response: 0.36, dampingFraction: 1).delay(0.14)

  // MARK: Ears

  /// The black of ears that make way for a card stays this long: the card grows out of it and covers it.
  static let earsStay = Duration.milliseconds(150)
  /// What stays in the ears moves over to its new place as soon as the rest has left them, and what comes back as a card
  /// goes waits for its black.
  static func ears(isCardOut: Bool) -> Animation { .easeOut(duration: 0.15).delay(isCardOut ? 0.06 : 0.2) }
  /// What is new in an ear waits so much longer, until what moves there has passed.
  static let earDelay = 0.09

  // MARK: Answers

  /// The answer just given stays alone on the card this long, lit, before the next request comes, and before the card goes
  /// home: that waits for the leap of the one who waits.
  static let hold = 0.12
  static let joy = 0.18
  static func answerOut(after wait: Double) -> Animation { .easeOut(duration: 0.12).delay(wait) }
  /// The white one is at its full white as a click on it begins to count.
  static func wake(after wait: Double) -> Animation { .easeIn(duration: CardRules.deafTime / .seconds(1)).delay(wait) }
}

/// Where a card or a line is on its way, for its black and its rows.
struct CardStage: Equatable {
  /// The answer the person has just given.
  struct Taken: Equatable {
    var request: NotchCardsFeature.Request.ID
    var button: String
  }

  /// How large it is once it is out.
  var size = CGSize.zero
  /// What it grows out of, in its own coordinates: the closed notch, or a drop under the menu bar icon.
  var bud = CGRect.zero
  /// The closed notch has ears, and so another outline.
  var hasEars = false
  /// Out, or on its way there.
  var isOut = true
  /// Where the request in sight came from: 1 the right, −1 the left, 0: its words changed in place.
  var side: CGFloat = 0
  /// Until the card goes on to something else than what follows it.
  var taken: Taken?
  /// The one who waits closes the card, and where it takes hold of the lower edge.
  var closing: Closing?
  var grip: CGFloat = 0

  /// What comes after an answer waits for it.
  var wait: Double { taken == nil ? 0 : isOut ? CardMotion.hold : CardMotion.joy }

  /// The button or the row that answered this request.
  func answer(to request: NotchCardsFeature.Request.ID) -> String? {
    taken.flatMap { $0.request == request ? $0.button : nil }
  }
}

extension EnvironmentValues {
  @Entry var cardStage = CardStage()
  /// What this view stands in is there, or comes; otherwise it goes, or is still to come.
  @Entry var isCardRowIn = true
  /// This view's row has the answer just given.
  @Entry fileprivate var holdsAnswer = false
}

/// The black of a card or a line in its full size, `rect`: its bud at progress 0, all of it at 1. The sides get there before
/// the edge at the bottom, so whatever that uncovers has its full width, and go last on the way back.
///
/// Its size is the layout's, as the places of the rows are, so at a turn they move as one.
struct CardOutline: Shape {
  var progress: CGFloat
  let bud: CGRect
  let hasEars: Bool
  /// It hangs from the top edge of the screen, with shoulders there; otherwise it has corners all around.
  let hangs: Bool
  /// For a hairline around it.
  var inset: CGFloat = 0
  /// Where the one who waits holds its lower edge, and how it pulls.
  var grip: CGFloat = 0
  var pull = CardPull()

  var animatableData: CGFloat {
    get { progress }
    set { progress = newValue }
  }

  func path(in rect: CGRect) -> Path {
    let sides = 1 - pow(1 - min(max(progress, 0), 1), 3)
    // Pulled up it draws its sides in too, as if it began to go.
    let left = rect.minX + bud.minX * (1 - sides) + pull.draw
    let right = rect.minX + bud.maxX + (rect.width - bud.maxX) * sides - pull.draw
    let height = bud.height + (rect.height - bud.height) * max(progress, 0) - 0.6 * pull.lift
    if hangs {
      let small = hasEars ? EarsMetrics.cornerRadius : VortexMetrics.notchCornerRadius
      let radius = small + (VortexMetrics.windowCornerRadius - small) * sides
      let shape = HangingShape(
        width: right - left, height: height, cornerRadius: radius,
        shoulder: VortexMetrics.shoulder * (hasEars ? 1 : sides), left: left
      )
      return bent(shape.path(in: rect), at: height, from: left + radius, to: right - radius)
    }
    let frame = CGRect(x: left, y: 0, width: right - left, height: height).insetBy(dx: inset, dy: inset)
    let radius = max(min(VortexMetrics.menuBarWindowCornerRadius - inset, frame.height / 2, frame.width / 2), 0)
    let path = RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: frame)
    return bent(path, at: frame.maxY, from: frame.minX + radius, to: frame.maxX - radius)
  }

  /// Where it is held the lower edge, at `low`, goes a little farther than the rest, with a slope to both sides.
  private func bent(_ path: Path, at low: CGFloat, from left: CGFloat, to right: CGFloat) -> Path {
    let top = low - 0.4 * pull.lift, grip = grip + Self.home(of: grip, bud) * (1 - min(max(progress, 0), 1))
    guard top != low, left < grip, grip < right else { return path }
    let (a, b) = (max(grip - 96, left), min(grip + 96, right)), isUp = top < low
    let slope = Path { slope in
      slope.move(to: CGPoint(x: b, y: low + (isUp ? 1 : -1)))
      slope.addLine(to: CGPoint(x: a, y: low + (isUp ? 1 : -1)))
      slope.addLine(to: CGPoint(x: a, y: low))
      slope.addCurve(
        to: CGPoint(x: grip, y: top), control1: CGPoint(x: (a + grip) / 2, y: low),
        control2: CGPoint(x: grip - (grip - a) * 0.38, y: top)
      )
      slope.addCurve(
        to: CGPoint(x: b, y: low), control1: CGPoint(x: grip + (b - grip) * 0.38, y: top),
        control2: CGPoint(x: (b + grip) / 2, y: low)
      )
      slope.closeSubpath()
    }
    return isUp ? path.subtracting(slope) : path.union(slope)
  }

  /// The way of the place where it is held as the sides draw in: that stays below the notch.
  static func home(of grip: CGFloat, _ bud: CGRect) -> CGFloat { (bud.midX - grip) * 0.45 }
}

extension CardOutline {
  /// With Reduce Motion it has its full size from the first frame on: it fades.
  init(_ stage: CardStage, hangs: Bool, reduceMotion: Bool) {
    self.init(
      progress: stage.isOut || reduceMotion ? 1 : 0, bud: stage.bud, hasEars: stage.hasEars, hangs: hangs, grip: stage.grip
    )
  }
}

/// A row of a card or a line, the `turn`th from the top: it comes after the black and goes before it. Whatever changes
/// inside moves with the row, as the row does with the edge.
struct CardRow<Content: View>: View {
  let turn: Int
  /// The person's answer is in it: that goes last.
  var hasAnswers = false
  @ViewBuilder let content: Content
  @Environment(\.cardStage) private var stage
  @Environment(\.cardPull) private var pull
  @Environment(\.isCardRowIn) private var isCardIn
  @Environment(\.reduceMotion) private var reduceMotion

  var body: some View {
    let isIn = stage.isOut && isCardIn
    let holds = hasAnswers && stage.taken != nil
    // The group moves a stack, not views that come and go, and one as wide as the card, whatever they say.
    VStack(spacing: 0) { content }
      .frame(maxWidth: .infinity)
      .geometryGroup()
      .environment(\.isCardRowIn, isIn || holds)
      .environment(\.holdsAnswer, holds)
      .animation(CardMotion.row(turn, isIn: isIn, holds: holds, after: stage.wait)) {
        $0.blur(radius: isIn || holds || reduceMotion ? 0 : CardMotion.rowBlur)
          .opacity(isIn ? 1 : 0)
          .offset(y: isIn || holds || reduceMotion ? 0 : -CardMotion.rowTravel)
      }
      // The lowest gives the most.
      .offset(y: -pull.lift * [0, 0.1, 0.3, 0.7][turn])
      .opacity(1 - pull.dim)
  }
}

/// One of the answers to a request, or with no `id` what stands among them: all but the one given goes at once.
struct AmongAnswers: ViewModifier {
  let request: NotchCardsFeature.Request.ID
  var id: String?
  @Environment(\.cardStage) private var stage

  func body(content: Content) -> some View {
    let given = stage.answer(to: request)
    content.animation(CardMotion.rowOut) { $0.opacity(given == nil || given == id ? 1 : 0) }
  }
}

extension View {
  /// What a row says: with another `id` something else is said, which slides in from the side of the next request, or
  /// takes the old one's place, as that goes. What `hangs` from the edge does so also as it comes and goes.
  func cardWords(_ id: some Hashable, turn: Int, slides: Bool = true, hangs: Bool = false) -> some View {
    self.id(id).transition(CardWords(turn: turn, slides: slides, hangs: hangs))
  }
}

private struct CardWords: Transition {
  let turn: Int
  let slides: Bool
  let hangs: Bool

  func body(content: Content, phase: TransitionPhase) -> some View {
    content
      .modifier(Slide(phase: phase, turn: turn, slides: slides))
      // Its row has no height without it, and lies on the edge.
      .visualEffect { [isUp = hangs && !phase.isIdentity] words, row in words.offset(y: isUp ? -row.size.height : 0) }
  }

  private struct Slide: ViewModifier {
    let phase: TransitionPhase
    let turn: Int
    let slides: Bool
    /// Read as it moves: what leaves goes the way the next one comes.
    @Environment(\.cardStage) private var stage
    @Environment(\.isCardRowIn) private var isRowIn
    @Environment(\.holdsAnswer) private var holdsAnswer
    @Environment(\.reduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
      let isIn = phase.isIdentity
      let holds = holdsAnswer && phase == .didDisappear
      content
        .environment(\.isCardRowIn, isRowIn && (isIn || holds))
        .geometryGroup()
        .animation(CardMotion.row(turn, isIn: isIn, holds: holds, after: stage.wait - (isIn ? CardMotion.wordsLead : 0))) {
          $0.blur(radius: isIn || reduceMotion ? 0 : CardMotion.rowBlur)
            .opacity(isIn ? 1 : 0)
            // As far as it stands from the card's side: it never gets there.
            .offset(x: reduceMotion || !slides ? 0 : -phase.value * stage.side * CardMetrics.padding)
        }
    }
  }
}

/// A card in a line's place, or a line in a card's: the rows of one go as those of the other come.
struct CardRows: Transition {
  func body(content: Content, phase: TransitionPhase) -> some View {
    // Within a whole card that comes or goes they do as that does.
    content.transformEnvironment(\.isCardRowIn) { $0 = $0 && phase.isIdentity }
  }
}

/// With Reduce Motion a card doesn't grow or shrink: one of another height comes in its place, and that goes once it is
/// covered.
struct CardExchange: Transition {
  func body(content: Content, phase: TransitionPhase) -> some View {
    content
      .environment(\.isCardRowIn, phase.isIdentity)
      .animation(phase == .didDisappear ? .easeIn(duration: 0.1).delay(0.12) : .easeOut(duration: 0.12)) {
        $0.opacity(phase.isIdentity ? 1 : 0)
      }
  }
}
