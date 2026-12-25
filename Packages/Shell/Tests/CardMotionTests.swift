import SwiftUI
import Testing
import VortexCore

@testable import VortexShell

/// How a card and a line move: what is ahead of what. The pictures of it are for the eye.
@MainActor
struct CardMotionTests {
  static let place = CardPlace.notch(CGRect(x: 0, y: 0, width: 185, height: 32), earWidth: 0)

  /// No word is ever outside the black, neither as a card comes and goes nor as one way breaks into another: he may turn the
  /// card, hide a request and answer it as soon as it hears him. The samples: 1 with limits, 3 the same and higher, 2 as
  /// high without them, 4 low, 6 a box that scrolls and 9 options, both as high as others may be, 7 a box that fits. A long
  /// question is higher than all of them. 10 has a white button under its rows, 11 a sample.
  ///
  /// Not on macOS 26: in the frames SwiftUI makes there for a test, what a transition brings or takes moves with the edge and
  /// not in its own time. On the screen it keeps to that there too.
  @Test
  @available(macOS 27, *)
  func noWordLeavesTheBlack() async {
    let deaf = CardRules.deafTime / .seconds(1)
    func expectInside(_ way: Comment, from first: CardContent, for time: Double = 1, _ go: (CardFilm) -> Void) async {
      // Other tests on the main thread wait in real time.
      await Task.yield()
      let film = CardFilm(first, at: Self.place)
      film.comeOut()
      film.watch(time)
      go(film)
      film.watch(0.5)
      // The hairline over the limits ends in the edge's own softness.
      #expect(film.mostOutside < 10, way)
    }
    let highest = sample(1) { $0.rows = (1...9).map { .init(id: "\($0)", title: "Chat \($0)") } }
    await expectInside("the highest comes and goes", from: highest) { $0.goBack() }
    await expectInside("turned to a lower one as it comes", from: sample(3, of: 2), for: 0.3) { $0.show(sample(1, 2, of: 2)) }
    await expectInside("a lower one whose limits come", from: sample(2, of: 2)) { $0.show(sample(1, 2, of: 2)) }
    await expectInside("two lower ones", from: sample(3, of: 3)) { $0.show(sample(1, 2, of: 3)); $0.watch(0.3); $0.show(sample(4, 3, of: 3)) }
    await expectInside("two turns, and no limits", from: sample(3, of: 3)) { $0.show(sample(1, 2, of: 3)); $0.watch(0.3); $0.show(sample(2, 3, of: 3)) }
    await expectInside("a lower one, then hidden", from: sample(3, of: 2)) { $0.show(sample(1, 2, of: 2)); $0.watch(deaf); $0.goBack() }
    await expectInside("a higher one, then hidden", from: sample(4, of: 2)) { $0.show(sample(3, 2, of: 2)); $0.watch(deaf); $0.goBack() }
    // The rules let it out a moment before the black begins to drop.
    await expectInside("answered at once", from: sample(4), for: deaf - 0.05) { $0.answer("open"); $0.goBack() }
    await expectInside("both answered", from: sample(3, of: 2)) {
      $0.answer("delete")
      $0.show(sample(1))
      $0.watch(CardMotion.hold + deaf)
      $0.answer("yes")
      $0.goBack()
    }
    await expectInside("a low one, then a box", from: sample(4, of: 2)) { $0.show(sample(6, 2, of: 2)) }
    await expectInside("a low one, then options, then a box", from: sample(4, of: 3)) {
      $0.show(sample(9, 2, of: 3))
      $0.watch(deaf)
      $0.show(sample(6, 3, of: 3))
    }
    await expectInside("a box, then options, then answered", from: sample(6, of: 2)) {
      $0.show(sample(9, 2, of: 2))
      $0.watch(deaf)
      $0.answer("1")
      $0.goBack()
    }
    func question(_ index: Int) -> CardContent {
      sample(9, index, of: 2) { card in
        card.title = String(repeating: "Where should the settings live? ", count: 12)
        for row in card.rows.indices { card.rows[row].detail = String(repeating: "Easy to read. ", count: 5 * (row + 1)) }
      }
    }
    await expectInside("a box, then a long question, then answered", from: sample(6, of: 2)) {
      $0.show(question(2))
      $0.watch(deaf)
      $0.answer("1")
      $0.goBack()
    }
    await expectInside("a long question, then a box", from: question(1)) { $0.show(sample(6, 2, of: 2)) }
    await expectInside("a box, then answers one under another", from: sample(7, of: 2)) { $0.show(sample(3, 2, of: 2)) }
    func written(_ number: Int, _ draft: String) -> CardContent {
      guard case var .card(page) = sample(number) else { return sample(number) }
      (page.isWriting, page.takesWords, page.draft) = (true, true, draft)
      return .card(page)
    }
    await expectInside("answers with samples, then with ticks, then answered", from: sample(11, of: 2)) {
      $0.show(sample(10, 2, of: 2))
      $0.watch(deaf)
      $0.answer("answer")
      $0.goBack()
    }
    for number in [1, 9, 10] {
      await expectInside("a line to write in, which grows, then the answers, and the line again, sent", from: sample(number)) {
        $0.show(written(number, ""))
        $0.watch(deaf)
        $0.show(written(number, "a\nb\nc\nd"))
        $0.watch(0.3)
        $0.show(sample(number))
        $0.watch(0.1)
        $0.show(written(number, "a"))
        $0.watch(deaf)
        $0.answer("write")
        $0.goBack()
      }
    }
    await expectInside("a box in a line's place", from: line) { $0.show(sample(6)) }
    await expectInside("in a line's place, then a line", from: line) { $0.show(sample(1)); $0.watch(deaf); $0.show(line); $0.watch(0.3); $0.goBack() }
  }

  /// All of the card gives as the one who waits pulls at it: nor is a word outside the black then, or as the card goes.
  @Test(arguments: [false, true])
  func noWordLeavesTheBlackAsItIsClosed(isCaught: Bool) async {
    let icon = CGRect(x: 439, y: 0, width: 22, height: 24)
    for place in [Self.place, .menuBar(icon: icon, visibleFrame: CGRect(x: 0, y: -900, width: 900, height: 900))] {
      let film = CardFilm(sample(1), at: place)
      func watch(_ seconds: Double) async {
        // A picture of every third frame is enough, and leaves time for others on the main thread.
        for _ in 0..<Int(seconds * 20) {
          await Task.yield()
          film.run(2.0 / 60)
          film.watch(1.0 / 60)
        }
      }
      film.comeOut()
      film.run(1)
      film.model.close(.comes)
      film.run(CardMotion.arrival)
      film.model.close(.pulls)
      if isCaught {
        await watch(1.8)
        film.model.close(.caught)
      } else {
        await watch(CardMotion.closing - CardMotion.arrival)
        film.goBack()
      }
      await watch(0.6)
      #expect(film.mostOutside < 10)
    }
  }

  /// The one who closes it holds the edge where it covers no letter: under a bar, which is wider, or anywhere without limits.
  @Test
  func theEdgeIsHeldUnderABar() {
    func bar(_ x: CGFloat, _ width: CGFloat) -> CGRect { CGRect(x: x, y: 190, width: width, height: 3) }
    #expect(CardMotion.grip(under: [], width: 440) == 286)
    #expect(CardMotion.grip(under: [bar(66, 200)], width: 440) == 256)
    #expect(CardMotion.grip(under: [bar(66, 280)], width: 440) == 286)
    #expect(CardMotion.grip(under: [bar(64, 24), bar(207, 24), bar(351, 24)], width: 440) == 221)
    // On a real card there is one, over all of its width.
    let film = CardFilm(sample(1), at: Self.place)
    film.comeOut()
    film.run(1)
    let stage = film.model.stage
    for x in stride(from: stage.grip - 9, through: stage.grip + 8, by: 1) {
      #expect(film.light(in: CGRect(x: x, y: stage.size.height - 18, width: 1, height: 2)) > 0.1)
    }
  }

  /// The edge overshoots, and the panel has room for that.
  @Test
  func thePanelHasRoomForTheEdge() {
    let size = CGSize(width: 440, height: CardMetrics.maxHeight)
    let edges = stride(from: 0, through: 1, by: 1.0 / 120).map { time in
      let progress = CardMotion.drop.value(target: 1.0, time: time)
      let outline = CardOutline(progress: progress, bud: Self.place.bud(for: size), hasEars: false, hangs: true)
      return outline.path(in: CGRect(origin: .zero, size: size)).boundingRect.maxY
    }
    let lowest = edges.max() ?? 0
    #expect(lowest > size.height + 2 && lowest < size.height + CardMotion.overshoot)
  }

  /// The card's black begins and ends as the closed notch is drawn then, with its ears or without: nothing shows as one
  /// takes the other's place.
  @Test(arguments: [0, 44], [0, 61])
  func theCardGoesFromTheClosedNotchAndBackIntoIt(earWidth: CGFloat, laterEarWidth: CGFloat) {
    let size = CGSize(width: 440, height: 205)
    func bud(of stage: CardStage) -> CGRect {
      let outline = CardOutline(progress: 0, bud: stage.bud, hasEars: stage.hasEars, hangs: true)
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

  // MARK: What a panel shows

  func sample(_ number: Int, _ index: Int = 1, of count: Int = 1, _ change: (inout NotchCard) -> Void = { _ in }) -> CardContent {
    var card = CardSamples.cards[number - 1]
    change(&card)
    return .card(CardPage(id: .init(feature: CardSamples.feature, card: card.id), card: card, index: index, count: count))
  }

  var line: CardContent {
    .line(.init(id: .init(feature: CardSamples.feature, line: "b"), line: CardSamples.lines[1], cameAtTheMac: .zero))
  }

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

  /// The box says so as the card comes or turns: the answer wakes, and all that moves goes on.
  @Test
  func readingABoxMovesNothing() {
    let model = CardPanelModel(content: page("a", 1, of: 2), place: Self.place)
    show(permission(isRead: false), in: model)
    let stage = model.stage
    #expect(stage.side == 1)
    model.read()
    #expect(model.content == permission() && model.stage == stage)
  }

  func permission(warning: String? = nil, isRead: Bool = true) -> CardContent {
    let card = NotchCard.permission("b", "rm a.txt", warning: warning)
    return .card(CardPage(id: .init(feature: "claude", card: "b"), card: card, index: 2, count: 2, isReady: isRead))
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
      #expect(film.light(in: spot) > 0.9, way)
      film.run(0.5)
    }
    film.comeOut()
    expectWaking(film, "as the card comes")
    film.show(page("b", 2, of: 3))
    expectWaking(film, "as it turns")
    film.answer("yes")
    film.show(page("c", 2, of: 2))
    expectWaking(film, after: CardMotion.hold, "after an answer")

    let news = CardFilm(line, at: Self.place)
    news.comeOut()
    news.run(1)
    news.show(page("a", 1, of: 1))
    expectWaking(news, "in a line's place")
  }

  /// Until its box was read it sleeps on, and beside a warning it is never white.
  @Test
  func theUnreadAnswerSleepsOn() {
    func light(warning: String? = nil, isRead: Bool) -> Double {
      let film = CardFilm(permission(warning: warning, isRead: false), at: Self.place)
      film.comeOut()
      film.run(1.5)
      if isRead { film.model.read() }
      film.run(0.6)
      return film.light(in: CGRect(x: 416, y: film.model.stage.size.height - 34, width: 1, height: 1))
    }
    #expect(light(isRead: false) < 0.6 && light(isRead: true) > 0.9)
    let (unread, read) = (light(warning: "Deletes files", isRead: false), light(warning: "Deletes files", isRead: true))
    #expect(unread < read && read < 0.3)
  }

  /// The one who waits stands on the white answer, and is gone once the request needs none.
  @Test
  func theOneWhoWaitsStandsOnlyOnAnAnswer() {
    func eyes(_ film: CardFilm) -> Double {
      film.run(1)
      // Right above the button.
      return film.light(in: CGRect(x: 370, y: film.model.stage.size.height - 72, width: 54, height: 18))
    }
    let film = CardFilm(page("a", 1, of: 1), at: Self.place)
    film.comeOut()
    #expect(eyes(film) > 0.8)
    film.show(page("a", 1, of: 1, isOver: true))
    #expect(eyes(film) < 0.1)
    let quiet = CardFilm(page("a", 1, of: 1, answer: .other), at: Self.place)
    quiet.comeOut()
    #expect(eyes(quiet) < 0.1)
    // Under rows too, and it stays there as another card like that takes its place.
    let below = CardFilm(sample(10) { $0.meters = [] }, at: Self.place)
    below.comeOut()
    #expect(eyes(below) > 0.8)
    below.show(sample(10) { ($0.id, $0.meters) = ("b", []); $0.rows.removeLast() })
    #expect(eyes(below) > 0.8)
  }

  /// It closes the card from the edge, also one without a button for it to stand on, and then nobody is on the button.
  /// Stopped, it is back there.
  @Test(arguments: [NotchCard.Button.Kind.main, .other])
  func itIsAtTheEdgeOrOnItsButton(answer: NotchCard.Button.Kind) {
    let film = CardFilm(page("a", 1, of: 1, answer: answer), at: Self.place)
    let (height, grip) = (film.model.stage.size.height, film.model.stage.grip), isOnButton = answer == .main
    func expect(atTheEdge: Bool, after seconds: Double) {
      film.run(seconds)
      #expect((film.light(in: CGRect(x: grip - 8, y: height - 12, width: 16, height: 11)) > 0.8) == atTheEdge)
      #expect((film.light(in: CGRect(x: 370, y: height - 72, width: 54, height: 18)) > 0.8) == (isOnButton && !atTheEdge))
    }
    film.comeOut()
    expect(atTheEdge: false, after: 1)
    film.model.close(.comes)
    expect(atTheEdge: true, after: CardMotion.arrival)
    film.model.close(.pulls)
    expect(atTheEdge: true, after: 1.2)
    film.model.close(.caught)
    expect(atTheEdge: true, after: 0.3)
    film.run(CardMotion.caught - 0.3)
    film.model.close(nil)
    expect(atTheEdge: false, after: 0.7)
  }
}
