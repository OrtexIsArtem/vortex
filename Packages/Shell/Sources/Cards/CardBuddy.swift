import SwiftUI
import VortexCore

/// The one who waits stands on the white button, under the arrows, where nothing else is, and stays there as the card
/// turns. It comes last, looks where the pointer is, and is glad of an answer, whichever it is. It takes no room.
struct CardBuddy: View {
  let page: CardPage
  let isNeeded: Bool
  let mainWidth: CGFloat
  /// The upper edge of the white button, from the top of the card below the notch.
  let edge: CGFloat
  @Environment(CardPanelModel.self) private var panel: CardPanelModel?
  @Environment(\.cardStage) private var stage
  @Environment(\.isCardRowIn) private var isRowIn
  @Environment(\.reduceMotion) private var reduceMotion

  /// So far from the card's side it never touches the question.
  private static let farthest: CGFloat = 77

  var body: some View {
    let isIn = stage.isOut && isRowIn && isNeeded, isGlad = stage.taken != nil
    let isWorried = page.card.isProblem || page.card.box?.warning != nil
    let ground: [AnyHashable] = [page.id, page.isWriting]
    NotchBuddyView(
      cue: .init(
        mood: isWorried ? .worried : .waiting, isGlad: isGlad, isOut: isIn && stage.closing == nil, closing: stage.closing,
        ground: ground, wait: stage.wait
      ),
      isOnCard: true, home: home, gaze: gaze
    )
    .frame(width: 0, height: 0, alignment: .bottom)
    .offset(x: -fromSide)
    // On its way to the side it goes up and down with its row all the same.
    .geometryGroup()
    // It moves with its button as that comes. It goes with the words, but home with an answer, unless a line comes there.
    .animation(CardMotion.rowIn(2)) { $0.offset(y: isIn || isGlad || reduceMotion ? 0 : -CardMotion.rowTravel) }
    .animation(fade(isIn: isIn, isGlad: isGlad)) { $0.opacity(isIn || isGlad && !stage.isOut && !reduceMotion ? 1 : 0) }
  }

  /// It comes in its own way; with Reduce Motion it fades, after its button and with the answer.
  private func fade(isIn: Bool, isGlad: Bool) -> Animation? {
    if isIn { return reduceMotion ? CardMotion.rowIn(3, after: stage.wait) : nil }
    return isGlad ? CardMotion.answerOut(after: stage.wait) : CardMotion.rowOut
  }

  /// Its middle over the middle of the button.
  private var fromSide: CGFloat { min(CardMetrics.padding + mainWidth / 2, Self.farthest).rounded() }

  /// The middle of the notch, or of what the card grew out of; its eyes stand higher than its paws.
  private var home: CGSize {
    CGSize(width: stage.bud.midX - stage.size.width + fromSide, height: 8 - edge)
  }

  /// The pointer; or, while the person writes, about where the next letter goes: it reads along.
  private var gaze: CGVector {
    let next = CGPoint(x: 60 + CGFloat(page.draft.count % 45) * 7, y: edge + 18)
    guard let point = page.isWriting ? next : panel?.pointer else { return .zero }
    return CGVector(from: CGPoint(x: stage.size.width - fromSide, y: edge - 7), to: point)
  }
}
