import SwiftUI
import Testing
import VortexCore

@testable import VortexShell

/// How a card and a line move: what is ahead of what. The pictures of it are for the eye.
@MainActor
struct CardMotionTests {
  static let place = CardPlace.notch(CGRect(x: 0, y: 0, width: 185, height: 32), earWidth: 0)

  /// The black a moment after it began to drop.
  func black(_ size: CGSize, at time: Double) -> CGRect {
    let progress = CardMotion.drop.value(target: 1.0, time: time)
    let outline = CardOutline(progress: progress, size: size, bud: Self.place.bud(for: size), hasEars: false, hangs: true)
    return outline.path(in: CGRect(origin: .zero, size: size)).boundingRect
  }

  /// At every moment whatever shows of a row lies inside the black: at a card's bottom the answers, the words under its
  /// rows or the limits, at its sides the row that comes first, under a line's title its second row. A word is seen from 2 % on, its blur with it.
  @Test(arguments: [(440, 205, 3, 10), (440, 205, 2, 16), (440, 110, 2, 16), (440, 380, 3, 10), (440, 380, 2, 14), (460, 380, 2, 16), (400, 76, 1, 6), (400, 76, 0, 22)])
  func theBlackIsAheadOfEveryRow(width: CGFloat, height: CGFloat, turn: Int, room: CGFloat) {
    let size = CGSize(width: width, height: height)
    for time in stride(from: 0, through: 0.6, by: 1.0 / 120) {
      let black = black(size, at: time)
      for (turn, isLast) in [(turn, true), (0, false)] {
        let shown = CardMotion.row.value(target: 1.0, time: max(time - CardMotion.rowDelay(turn), 0))
        guard shown > 0.02 else { continue }
        let blur = CardMotion.rowBlur * (1 - shown)
        if isLast { #expect(height - room - CardMotion.rowTravel * (1 - shown) + blur < black.maxY, "\(Int(time * 1000)) ms") }
        #expect(black.minX < CardMetrics.padding - blur && black.maxX > width - CardMetrics.padding + blur, "\(Int(time * 1000)) ms")
      }
    }
  }

  /// The edge overshoots, and the panel has room for that.
  @Test
  func thePanelHasRoomForTheEdge() {
    let size = CGSize(width: 440, height: CardMetrics.maxHeight)
    let lowest = stride(from: 0, through: 1, by: 1.0 / 120).map { black(size, at: $0).maxY }.max() ?? 0
    #expect(lowest > size.height + 2 && lowest < size.height + CardMotion.overshoot)
  }

  /// The card's black begins and ends as the closed notch is drawn then, with its ears or without: nothing shows as one
  /// takes the other's place.
  @Test(arguments: [0, 44], [0, 61])
  func theCardGoesFromTheClosedNotchAndBackIntoIt(earWidth: CGFloat, laterEarWidth: CGFloat) {
    let size = CGSize(width: 440, height: 205)
    func bud(of stage: CardStage) -> CGRect {
      let outline = CardOutline(progress: 0, size: size, bud: stage.bud, hasEars: stage.hasEars, hangs: true)
      return outline.path(in: CGRect(origin: .zero, size: size)).boundingRect
    }
    func closedNotch(earWidth: CGFloat) -> CGRect {
      let notch = CGRect(x: (size.width - 185) / 2, y: 0, width: 185, height: 32)
      return ScreenGeometry.earsFrame(notch: notch, earWidth: earWidth, shoulder: VortexMetrics.shoulder)
    }
    let model = CardPanelModel(content: page("a", 1, of: 1), place: Self.place.with(earWidth: earWidth))
    #expect(bud(of: model.stage) == closedNotch(earWidth: earWidth))
    model.comeOut()
    model.goBack(earWidth: laterEarWidth)
    #expect(bud(of: model.stage) == closedNotch(earWidth: laterEarWidth))
  }

  /// The answer goes home with the black, wherever that is on its way: it never leaves it.
  @Test(arguments: [0, 0.2, 0.5, 0.9, 1, 1.05])
  func theAnswerGoesHomeInsideTheBlack(progress: CGFloat) {
    let size = CGSize(width: 440, height: 205), panel = CGRect(x: 0, y: 0, width: 460, height: 380)
    let outline = CardOutline(progress: progress, size: size, bud: Self.place.bud(for: size), hasEars: false, hangs: true)
    let way = GoingHome(outline: outline, isOn: true).effectValue(size: panel.size)
    let corners = [CGPoint(x: 10, y: 205), CGPoint(x: 450, y: 205)].map { $0.applying(way) }
    let black = outline.path(in: panel).boundingRect
    #expect(corners.allSatisfy { abs($0.y - black.maxY) < 0.01 })
    #expect(progress > 1 || corners[0].x >= black.minX && corners[1].x <= black.maxX)
  }

  // MARK: What a panel shows

  func page(
    _ id: String, _ index: Int, of count: Int, title: String = "Push?", answer: NotchCard.Button.Kind = .main, isOver: Bool = false
  ) -> CardContent {
    let card = NotchCard(id: id, sender: "Claude", title: title, buttons: [.init(id: "yes", title: "Yes", kind: answer)])
    return .card(CardPage(id: .init(feature: "claude", card: id), card: card, index: index, count: count, isOver: isOver))
  }

  func show(_ content: CardContent, in model: CardPanelModel) {
    model.show(content, size: content.size(at: Self.place))
  }

  /// The next request comes from the right and the one before from the left; other words stay where they are.
  @Test
  func aRequestComesFromItsSide() {
    let model = CardPanelModel(content: page("a", 1, of: 2), place: Self.place)
    show(page("b", 2, of: 2), in: model)
    #expect(model.stage.side == 1)
    show(page("b", 2, of: 2, title: "Push it all?"), in: model)
    #expect(model.stage.side == 0)
    show(page("a", 1, of: 2), in: model)
    #expect(model.stage.side == -1)
  }

  /// An answer is felt while the card goes, or while the next request comes; after that it is forgotten.
  @Test
  func anAnswerIsFeltOnce() {
    let last = CardPanelModel(content: page("a", 1, of: 1), place: Self.place, isOut: true)
    last.take("yes", of: .init(feature: "claude", card: "a"))
    last.goBack(earWidth: 0)
    #expect(last.isAnswered && last.stage.taken?.button == "yes")

    let model = CardPanelModel(content: page("a", 1, of: 2), place: Self.place, isOut: true)
    model.take("yes", of: .init(feature: "claude", card: "a"))
    show(page("b", 1, of: 1), in: model)
    #expect(!model.isAnswered && model.stage.taken?.button == "yes")
    model.goBack(earWidth: 0)
    #expect(model.stage.taken == nil)
  }

  /// The white answer is at its full white only as a click on it counts: as the card comes, as it turns, after an answer
  /// and in a line's place.
  @Test
  func theWhiteAnswerWakesWithEveryRequest() {
    let film = CardFilm(page("a", 1, of: 3), at: Self.place)
    // In the capsule, beside its word.
    let spot = CGRect(x: 416, y: film.model.stage.size.height - 34, width: 1, height: 1)
    func expectWaking(_ film: CardFilm, after wait: Double = 0, _ way: Comment) {
      film.run(wait + 0.4)
      #expect(film.light(in: spot) < 0.8, way)
      film.run(0.15)
      #expect(film.light(in: spot) > 0.94, way)
      film.run(0.5)
    }
    film.comeOut()
    expectWaking(film, "as the card comes")
    film.show(page("b", 2, of: 3))
    expectWaking(film, "as it turns")
    film.model.take("yes", of: .init(feature: "claude", card: "b"))
    film.show(page("c", 2, of: 2))
    expectWaking(film, after: CardMotion.hold, "after an answer")

    let news = NotchLine(id: "done", title: "Done", staysFor: .seconds(3))
    let line = CardFilm(.line(.init(id: .init(feature: "claude", line: "done"), line: news, cameAtTheMac: .zero)), at: Self.place)
    line.comeOut()
    line.run(1)
    line.show(page("a", 1, of: 1))
    expectWaking(line, "in a line's place")
  }
}
