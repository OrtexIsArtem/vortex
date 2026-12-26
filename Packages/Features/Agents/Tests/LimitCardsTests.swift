import ComposableArchitecture
import Foundation
import Testing
import VortexCore
import VortexPlatform

@testable import FeatureAgents

/// The account's limits at the notch: the numbers on every card, a word at the threshold, a marker while Claude works.
@MainActor
struct LimitCardsTests {
  let agents = AgentsHarness()

  /// It starts over in two hours, and the week in three days.
  private static let fiveHourReset = AgentsHarness.start + 2 * 3600
  private static let weekReset = AgentsHarness.start + 3 * 86400

  /// What Claude Code measures after an answer; nil: it doesn't tell.
  private func measured(
    _ fiveHour: Int?, _ week: Int?, context: Int? = nil, fiveHourReset: Date? = fiveHourReset, weekReset: Date? = weekReset
  ) -> ChatEvent.Kind {
    .measured(
      Measure(
        fiveHour: fiveHour.map { .init(percent: $0, resetsAt: fiveHourReset) },
        week: week.map { .init(percent: $0, resetsAt: weekReset) },
        context: context
      )
    )
  }

  /// The line has been.
  private func passes(_ line: String) async {
    await agents.store.send(.notch(.lineEnded(line)))
  }

  private func marker(_ left: String?, _ right: String?, inOneEar: String) -> NotchIndicator {
    func items(_ text: String?) -> [NotchIndicator.Item] { text.map { [.text($0)] } ?? [] }
    return NotchIndicator(leading: items(left), trailing: items(right), inOneEar: items(inOneEar), priority: .gauge)
  }

  // MARK: On the cards

  @Test
  func everyCardHasBothLimitsAndItsContext() async {
    for (chat, context) in [("a", 48), ("b", 12), ("c", 30), ("d", 99)] {
      await agents.hear(measured(72, 91, context: context), from: .test(chat))
    }
    await agents.hear(.asks(), from: .test("a"))
    await agents.hear(.waits(.plan("1. Do it")), from: .test("b"))
    await agents.hear(.failed(.signIn), from: .test("c"))
    await agents.passes("c/failed-1")
    await agents.hear(.asks(), from: .test("d"))
    await agents.press("0", on: "d/question-1")
    await agents.reply(false)
    #expect(agents.cards.map(\.id) == ["a/question-1", "b/wait-1", "c/failed-1", "d/question-2"])
    #expect(agents.cards.allSatisfy { $0.meters.map(\.id) == ["fiveHour", "week", "context"] && $0.metersNote == nil })
    #expect(agents.cards.map { $0.meters.map(\.value) } == [0.48, 0.12, 0.3, 0.99].map { [0.72, 0.91, $0] })
    #expect(agents.cards.allSatisfy { Set($0.meters.map(\.title)).count == 3 && $0.meters.allSatisfy { $0.note == nil } })
    // The example stands for no chat.
    await agents.store.send(.connection(.exampleTapped))
    #expect(agents.cards.last?.id == "example" && agents.cards.last?.meters.map(\.value) == [0.72, 0.91])
  }

  @Test
  func anotherChatsNumbersCount() async {
    await agents.hear(measured(72, 91, context: 48), from: .test("a"))
    await agents.hear(.asks(), from: .test("a"))
    await agents.hear(measured(73, nil, context: 5), from: .test("b"))
    #expect(agents.cards.map { $0.meters.map(\.value) } == [[0.73, 0.91, 0.48]])
    // What an answer doesn't tell of keeps its last number.
    await agents.hear(measured(nil, 92), from: .test("a"))
    #expect(agents.cards.map { $0.meters.map(\.value) } == [[0.73, 0.92, 0.48]])
  }

  /// Nor is there one for the context alone.
  @Test
  func neverReadThereIsNoRow() async {
    await agents.hear(measured(nil, nil, context: 48))
    await agents.hear(.asks())
    #expect(agents.cards.map(\.meters) == [[]] && agents.markers == nil && agents.lines.isEmpty)
  }

  @Test
  func oneWindowAloneLeavesADash() async {
    await agents.hear(.asks())
    await agents.hear(measured(nil, 20))
    #expect(agents.cards.first?.meters.map(\.id) == ["fiveHour", "week"])
    #expect(agents.cards.first?.meters.map(\.value) == [nil, 0.2])
  }

  /// It says so without any event, and of the older number.
  @Test(.timeLimit(.minutes(10)))
  func afterTenMinutesItSaysAsOf() async throws {
    await agents.hear(.asks())
    await agents.hear(measured(20, 30))
    await agents.pass(.seconds(599))
    #expect(agents.cards.first?.metersNote == nil)
    await agents.pass(.seconds(1))
    let note = try #require(agents.cards.first?.metersNote)
    #expect(note.contains { $0.isNumber })
    await agents.hear(measured(21, nil))
    #expect(agents.cards.first?.metersNote == note)
    await agents.hear(measured(21, 30))
    #expect(agents.cards.first?.metersNote == nil)
    await agents.pass(.seconds(600))
    #expect(agents.cards.first?.metersNote.map { $0 != note } == true)
    // The next day a time alone would lie.
    await agents.pass(.seconds(86400))
    await agents.hear(.named)
    #expect(agents.cards.first?.metersNote.map { $0.count > note.count } == true)
  }

  @Test(.timeLimit(.minutes(10)))
  func pastItsResetADashNotZero() async {
    await agents.hear(.asks())
    await agents.hear(measured(20, 30))
    await agents.pass(.seconds(2 * 3600 - 1))
    #expect(agents.cards.first?.meters.map(\.value) == [0.2, 0.3])
    await agents.pass(.seconds(1))
    #expect(agents.cards.first?.meters.map(\.value) == [nil, 0.3])
  }

  /// One under another, each with its reset; how full a chat is belongs to no card of all of them.
  @Test(.timeLimit(.minutes(10)))
  func theChatsCardHasBothWithTheirResets() async {
    await agents.hear(measured(20, 30, context: 48))
    await agents.store.send(.chatsTapped)
    let meters = agents.cards.first?.meters ?? []
    #expect(meters.map(\.id) == ["fiveHour", "week"] && meters.map(\.value) == [0.2, 0.3])
    #expect(Set(meters.compactMap(\.note)).count == 2)
    await agents.pass(.seconds(2 * 3600))
    #expect(agents.cards.first?.meters.map { $0.note == nil } == [true, false])
    #expect(agents.cards.first?.metersNote != nil)
  }

  // MARK: The line at the threshold, then the marker

  @Test
  func theLineThenTheMarker() async throws {
    await agents.hear(.began)
    await agents.hear(measured(69, 20))
    #expect(agents.lines.isEmpty && agents.markers == nil)
    await agents.hear(measured(72, 20))
    let line = try #require(agents.lines.first)
    #expect(agents.lines.count == 1 && line.id == "limit" && line.staysFor == .seconds(6) && line.priority == 0)
    #expect(line.title.contains("72") && line.text != nil && line.app == nil)
    // It says so once, and only then there is a marker.
    #expect(agents.markers == nil)
    await passes("limit")
    #expect(agents.lines.isEmpty && agents.markers == marker("5h 72%", nil, inOneEar: "5h 72%"))
    await agents.hear(measured(80, 20))
    #expect(agents.lines.isEmpty && agents.markers == marker("5h 80%", nil, inOneEar: "5h 80%"))
    // Under the threshold it goes, and is news again.
    await agents.hear(measured(3, 20))
    #expect(agents.markers == nil)
    await agents.hear(measured(70, 20))
    #expect(agents.lines.map(\.id) == ["limit"] && agents.markers == nil)
  }

  /// One line, of the larger; then both markers.
  @Test
  func bothAtOnceAreOneLine() async {
    await agents.hear(.began)
    await agents.hear(measured(72, 95))
    #expect(agents.lines.map(\.id) == ["limit"] && agents.lines.first?.title.contains("95") == true)
    await passes("limit")
    #expect(agents.lines.isEmpty && agents.markers == marker("5h 72%", "w 95%", inOneEar: "w 95%"))
    await agents.hear(measured(97, 95))
    #expect(agents.markers?.inOneEar == [.text("5h 97%")])
  }

  @Test
  func eachMarkerKeepsItsSide() async {
    await agents.hear(.began)
    await agents.hear(measured(20, 91))
    await passes("limit")
    #expect(agents.markers == marker(nil, "w 91%", inOneEar: "w 91%"))
    // The other passes later, with a line of its own.
    await agents.hear(measured(70, 91))
    #expect(agents.lines.first?.title.contains("70") == true && agents.markers?.leading == [])
    await passes("limit")
    #expect(agents.markers == marker("5h 70%", "w 91%", inOneEar: "w 91%"))
  }

  /// The shell holds the line back until he is there: he reads what is true then.
  @Test
  func whileAwayItWaitsWithTheNewestNumber() async {
    await agents.hear(.began)
    await agents.hear(measured(72, 20))
    let first = agents.lines
    await agents.hear(measured(88, 20))
    #expect(agents.lines.map(\.id) == ["limit"] && agents.lines != first)
    #expect(agents.lines.first?.title.contains("88") == true && agents.markers == nil)
  }

  @Test(.timeLimit(.minutes(10)))
  func resetMeanwhileItIsTakenBack() async {
    await agents.hear(.began)
    await agents.hear(measured(72, 20))
    await agents.pass(.seconds(2 * 3600 - 1))
    #expect(agents.lines.map(\.id) == ["limit"])
    await agents.pass(.seconds(1))
    #expect(agents.lines.isEmpty)
  }

  /// A click on it shows more, and the shell says that it has been.
  @Test
  func openedItCallsTheChats() async {
    await agents.hear(measured(72, 20))
    await agents.store.send(.notch(.lineOpened("limit")))
    await passes("limit")
    #expect(agents.cards.map(\.id) == ["chats"] && agents.lines.isEmpty)
  }

  @Test
  func anotherDayHasItsDate() async {
    func isDated(_ date: Date) -> Bool? {
      agents.lines.first?.text?.contains("\(Calendar.current.component(.day, from: date))")
    }
    await agents.hear(measured(72, 20))
    #expect(isDated(Self.fiveHourReset) == false)
    await agents.hear(measured(20, 91))
    #expect(isDated(Self.weekReset) == true)
    // Without a reset there is nothing to say of it.
    await agents.hear(measured(20, 91, weekReset: nil))
    #expect(agents.lines.count == 1 && agents.lines.first?.text == nil)
  }

  // MARK: Several chats at once

  /// After every turn Claude Code tells the numbers of that chat's last answer again, however long that took, and another
  /// chat may have told newer ones since.
  @Test
  func anOlderNumberThatComesLastIsNoNews() async {
    await agents.hear(.began, from: .test("a"))
    await agents.hear(measured(69, 20), from: .test("a"))
    await agents.hear(measured(70, 20), from: .test("b"))
    await passes("limit")
    await agents.hear(measured(69, 20, context: 48), from: .test("a"))
    #expect(agents.markers == marker("5h 70%", nil, inOneEar: "5h 70%"))
    // How full the chat is that it tells of all the same.
    #expect(agents.store.state.chats[id: "a"]?.measure.context == 48)
    await agents.hear(measured(71, 20), from: .test("b"))
    #expect(agents.lines.isEmpty && agents.markers == marker("5h 71%", nil, inOneEar: "5h 71%"))
    // Its next answer counts again.
    await agents.hear(measured(72, 20), from: .test("a"))
    #expect(agents.markers == marker("5h 72%", nil, inOneEar: "5h 72%"))
  }

  /// He has reset the week himself while a chat was at a long answer: that one's 91% was before.
  @Test
  func theNumberFromBeforeAResetByHandIsNoNews() async {
    await agents.hear(.began, from: .test("a"))
    await agents.hear(measured(20, 91), from: .test("a"))
    await passes("limit")
    await agents.hear(measured(1, 0), from: .test("b"))
    #expect(agents.lines.isEmpty && agents.markers == nil)
    await agents.hear(measured(20, 91), from: .test("a"))
    #expect(agents.lines.isEmpty && agents.markers == nil)
    // The next time it is one.
    await agents.hear(measured(1, 90), from: .test("b"))
    #expect(agents.lines.map(\.id) == ["limit"] && agents.lines.first?.title.contains("90") == true)
  }

  @Test
  func anOlderNumberBringsNoLimitBack() async {
    await agents.hear(measured(99, 20), from: .test("a"))
    await agents.hear(measured(100, 20), from: .test("b"))
    await agents.hear(.failed(.limit), from: .test("b"))
    await agents.hear(measured(99, 20), from: .test("a"))
    #expect(agents.lines.map(\.id) == ["limit-out"])
  }

  /// Two accounts on one Mac, a chat of each at work: the numbers go back and forth, the word comes once.
  @Test
  func twoAccountsInTurnAreOneWord() async {
    var words = 0
    await agents.hear(.began, from: .test("a"))
    for step in 0..<6 {
      await agents.hear(measured(72 + step, nil), from: .test("a"))
      if !agents.lines.isEmpty {
        words += 1
        await passes("limit")
      }
      #expect(agents.markers?.leading == [.text("5h \(72 + step)%")])
      await agents.hear(measured(40 + step, nil, fiveHourReset: Self.fiveHourReset + 3600), from: .test("b"))
      #expect(agents.lines.isEmpty && agents.markers == nil)
    }
    #expect(words == 1)
  }

  // MARK: How long the markers stay

  /// Five minutes after the last work, and no longer than the limit. Nothing else happens meanwhile.
  @Test(.timeLimit(.minutes(10)))
  func theyGoByThemselves() async {
    await agents.hear(.began, from: .test("a"))
    await agents.hear(.began, from: .test("b"))
    await agents.hear(measured(72, 20))
    await passes("limit")
    await agents.hear(.says(), from: .test("a"))
    await agents.pass(.seconds(600))
    #expect(agents.markers != nil)
    await agents.hear(.says(), from: .test("b"))
    await agents.pass(.seconds(299))
    #expect(agents.markers != nil)
    await agents.pass(.seconds(1))
    #expect(agents.markers == nil)
    // With the next work it is there again, without a word, up to the reset.
    await agents.hear(.began, from: .test("a"))
    #expect(agents.markers != nil && !agents.lines.contains { $0.id == "limit" })
    await agents.pass(.seconds(2 * 3600 - 901))
    #expect(agents.markers != nil)
    await agents.pass(.seconds(1))
    #expect(agents.markers == nil)
  }

  @Test(.timeLimit(.minutes(10)))
  func agentsInTheBackgroundAreWork() async {
    await agents.hear(.began)
    await agents.hear(measured(72, 20))
    await passes("limit")
    await agents.hear(.says(agents: 1))
    await agents.pass(.seconds(3600))
    #expect(agents.markers != nil)
    await agents.hear(.says())
    await agents.pass(.seconds(300))
    #expect(agents.markers == nil)
  }

  /// It stands still until the person answers, and that can be days.
  @Test(.timeLimit(.minutes(10)))
  func aChatThatWaitsForHimIsNotAtWork() async {
    await agents.hear(.began)
    await agents.hear(measured(72, 20))
    await passes("limit")
    await agents.hear(.waits(.command("make", reason: nil)))
    await agents.pass(.seconds(299))
    #expect(agents.markers != nil)
    await agents.pass(.seconds(1))
    #expect(agents.markers == nil)
    await agents.hear(.goesOn)
    #expect(agents.markers != nil)
  }

  /// Whatever ends the work: a stop, an error, the chat's own end or its sleep.
  @Test(.timeLimit(.minutes(10)), arguments: [ChatEvent.Kind.stopped, .failed(.overloaded), .closed, .asleep])
  func everyEndOfWorkCounts(event: ChatEvent.Kind) async {
    await agents.hear(.began)
    await agents.hear(measured(72, 20))
    await passes("limit")
    await agents.pass(.seconds(3600))
    await agents.hear(event)
    #expect(agents.markers != nil)
    await agents.pass(.seconds(300))
    #expect(agents.markers == nil)
  }

  /// It doesn't tell that Esc has stopped a turn, so a marker could stay for ever.
  @Test
  func anOldTerminalIsNot() async {
    let old = Chat.test("a", home: .app(.iTerm), hasMod: false)
    await agents.hear(.began, from: old)
    await agents.hear(measured(72, 20), from: .test("b"))
    await passes("limit")
    #expect(agents.markers == nil)
    await agents.hear(.began, from: .test("b"))
    #expect(agents.markers != nil)
  }

  @Test
  func afterARelaunchTheMarkerWithoutTheLine() async {
    agents.set {
      $0.fiveHour.read(Measure.Limit(percent: 72, resetsAt: Self.fiveHourReset), at: AgentsHarness.start)
      $0.fiveHour.tell(at: AgentsHarness.start)
    }
    // Nobody works yet, as far as Vortex knows.
    await agents.hear(.named)
    #expect(agents.markers == nil && agents.lines.isEmpty)
    await agents.hear(.began)
    #expect(agents.markers == marker("5h 72%", nil, inOneEar: "5h 72%") && agents.lines.isEmpty)
  }

  // MARK: A used-up limit

  /// One line, however many chats stopped on it, instead of theirs; the number comes before the error.
  @Test
  func aUsedUpLimitSaysWhenItIsBack() async throws {
    await agents.hear(.began)
    await agents.hear(measured(100, 20))
    await agents.hear(.failed(.limit), from: .test("a"))
    await agents.hear(.failed(.limit), from: .test("b"))
    let line = try #require(agents.lines.first)
    #expect(agents.lines.count == 1 && line.id == "limit-out" && line.staysFor == .seconds(10) && line.priority == 2)
    #expect(line.text?.contains { $0.isNumber } == true && line.app == nil)
    // Both know now: neither a mark nor a word at the threshold follows.
    await passes("limit-out")
    #expect(agents.lines.isEmpty && agents.cards.isEmpty)
    #expect(agents.markers == marker("5h 100%", nil, inOneEar: "5h 100%"))
    // Whoever tries again hears it again.
    await agents.hear(.wrote, from: .test("a"))
    await agents.hear(.failed(.limit), from: .test("a"))
    #expect(agents.lines.map(\.id) == ["limit-out"] && agents.lines.first?.text == line.text)
  }

  /// Each chat stops as it next asks for something, and one that an agent wakes tries again by itself: he has been told.
  @Test(.timeLimit(.minutes(10)))
  func whoStopsLaterBringsNoLineOfItsOwn() async {
    func stops(_ chat: String) async -> [String] {
      await agents.pass(.seconds(30))
      await agents.hear(.began, from: .test(chat))
      await agents.hear(.failed(.limit), from: .test(chat))
      return agents.lines.map(\.id)
    }
    await agents.hear(.wrote, from: .test("b"))
    await agents.hear(measured(100, 20))
    #expect(await stops("a") == ["limit-out"])
    await passes("limit-out")
    for chat in ["b", "c", "a"] { #expect(await stops(chat).isEmpty) }
    #expect(agents.cards.isEmpty)
    // Where he writes himself he hears it again, and that alone.
    await agents.hear(.wrote, from: .test("b"))
    #expect(await stops("b") == ["limit-out"])
    await passes("limit-out")
    #expect(await stops("c").isEmpty)
    // The other limit is used up too, and back later: that he doesn't know.
    await agents.hear(measured(100, 100))
    #expect(await stops("c") == ["limit-out"])
    await passes("limit-out")
    // Nor does he know of the next one.
    await agents.pass(.seconds(3 * 86400))
    await agents.hear(measured(100, 3, fiveHourReset: AgentsHarness.start + 4 * 86400))
    #expect(await stops("a") == ["limit-out"])
  }

  /// Of two used-up ones the one that is back later counts.
  @Test
  func theLaterResetIsTheOneToWaitFor() async {
    await agents.hear(.failed(.limit))
    await agents.hear(measured(100, 20))
    let fiveHour = agents.lines.first?.title
    await agents.hear(measured(20, 100))
    let week = agents.lines.first?.title
    #expect(fiveHour != week && agents.lines.count == 1)
    await agents.hear(measured(100, 100))
    #expect(agents.lines.first?.title == week)
    await agents.hear(measured(100, 100, weekReset: AgentsHarness.start + 3600))
    #expect(agents.lines.first?.title == fiveHour)
  }

  /// It is none of the two that Vortex knows: then only its chat is known.
  @Test
  func aLimitNobodyMeasuresIsOnlyAnError() async {
    await agents.hear(.failed(.limit), from: .test("a", name: "Fix the login tests"))
    let alone = agents.lines
    #expect(alone.map(\.id) == ["limit-out"] && alone.first?.text == "Fix the login tests")
    #expect(alone.first?.app == ClaudeFinder.appID)
    await agents.hear(measured(72, 20))
    // At its threshold the other one waits for its turn.
    #expect(agents.lines == alone)
    await agents.hear(.failed(.limit), from: .test("b"))
    #expect(agents.lines.map(\.title) == alone.map(\.title) && agents.lines.first?.text == nil)
    await passes("limit-out")
    #expect(agents.lines.isEmpty && agents.cards.isEmpty)
    // Nobody can say when it is back, so whoever stops later says it too.
    await agents.hear(.failed(.limit), from: .test("c", name: "Write the docs"))
    #expect(agents.lines.map(\.id) == ["limit-out"] && agents.lines.first?.text == "Write the docs")
  }

  /// A click leads to its chat, and to all of them if there are several.
  @Test(.timeLimit(.minutes(10)))
  func openedItLeadsToWhoeverStopped() async {
    await agents.hear(measured(100, 20))
    await agents.hear(.failed(.limit), from: .test("b"))
    await agents.store.send(.notch(.lineOpened("limit-out")))
    await passes("limit-out")
    await agents.wait { !agents.opened.value.isEmpty }
    #expect(agents.opened.value == ["\(ClaudeFinder.appID) claude://resume?session=b"] && agents.cards.isEmpty)
    await agents.hear(.failed(.limit), from: .test("c"))
    await agents.hear(.failed(.limit), from: .test("d"))
    await agents.store.send(.notch(.lineOpened("limit-out")))
    #expect(agents.cards.map(\.id) == ["chats"])
  }

  /// Words about a limit come out only as long as they are true, whatever brought it back.
  @Test(.timeLimit(.minutes(10)), arguments: [true, false])
  func aLimitThatIsBackIsNoNews(byItself: Bool) async {
    await agents.hear(measured(100, 20))
    await agents.hear(.failed(.limit), from: .test("a"))
    #expect(agents.lines.map(\.id) == ["limit-out"])
    if byItself { await agents.pass(.seconds(2 * 3600)) } else { await agents.hear(measured(0, 20), from: .test("b")) }
    #expect(agents.lines.isEmpty)
    await agents.hear(measured(3, 20, fiveHourReset: AgentsHarness.start + 7 * 3600), from: .test("b"))
    #expect(agents.lines.isEmpty && agents.cards.isEmpty)
  }

  // MARK: The settings

  /// Each by itself.
  @Test
  func offTheLineAndTheMarkerGoTheNumbersStay() async {
    await agents.hear(.began, from: .test("works"))
    await agents.hear(.asks())
    await agents.hear(measured(72, 91))
    await passes("limit")
    await agents.store.send(.limitSwitched(.week, false))
    #expect(agents.markers == marker("5h 72%", nil, inOneEar: "5h 72%"))
    await agents.store.send(.limitSwitched(.fiveHour, false))
    #expect(agents.markers == nil && agents.cards.first?.meters.map(\.value) == [0.72, 0.91])
    // The next period isn't told either; on again it is.
    await agents.hear(measured(3, 91))
    await agents.hear(measured(75, 91))
    #expect(agents.lines.isEmpty)
    await agents.store.send(.limitSwitched(.fiveHour, true))
    #expect(agents.lines.map(\.id) == ["limit"])
    await agents.store.send(.limitSwitched(.fiveHour, false))
    #expect(agents.lines.isEmpty && agents.markers == nil)
  }

  @Test
  func aNewThresholdCountsAtOnce() async {
    await agents.hear(.began)
    await agents.hear(measured(20, 75))
    #expect(agents.lines.isEmpty)
    await agents.store.send(.thresholdChosen(.week, 70))
    #expect(agents.lines.map(\.id) == ["limit"])
    await passes("limit")
    #expect(agents.markers == marker(nil, "w 75%", inOneEar: "w 75%"))
    await agents.store.send(.thresholdChosen(.week, 90))
    #expect(agents.lines.isEmpty && agents.markers == nil)
    #expect(agents.store.state.settings.fiveHour.threshold == 70)
  }

  // MARK: A real run

  /// What Claude Code said while its limits grew, through both halves of the feature: the numbers jump, one is missing now
  /// and then, the resets move by a second. Each line passes as it comes.
  @Test
  func theRecordedRun() async throws {
    var seen: [String] = []
    for event in try ChatBookTests().play("measure-355", claudeApps: [78399]) {
      await agents.store.send(.heard(event))
      for line in agents.lines.map(\.id) {
        seen.append(line)
        await passes(line)
      }
      let ears = [agents.markers?.leading, agents.markers?.trailing].flatMap { $0 ?? [] }
      let texts = ears.map { if case let .text(text) = $0 { text } else { "" } }.joined(separator: ", ")
      if !texts.isEmpty, seen.last(where: { !$0.hasPrefix("limit") }) != texts { seen.append(texts) }
    }
    // On the used-up limit he tried once more.
    #expect(seen == [
      "limit", "5h 72%, w 91%", "5h 73%, w 91%", "5h 84%, w 91%", "5h 90%", "5h 100%", "limit-out", "limit-out",
    ])
  }

  // MARK: The ear, and the time

  /// The key takes the card away again; pointing at the ear a second time doesn't.
  @Test
  func theEarCallsTheChats() async {
    await agents.store.send(.notch(.earPressed))
    #expect(agents.cards.map(\.id) == ["chats"])
    await agents.store.send(.notch(.earPressed))
    #expect(agents.cards.map(\.id) == ["chats"])
    await agents.store.send(.chatsTapped)
    #expect(agents.cards.isEmpty)
  }

  /// However many moments there are to come, one effect sleeps, until the first; none once nothing is left to change.
  @Test(.timeLimit(.minutes(10)))
  func oneEffectSleepsUntilTheNextMoment() async {
    func sleeps(until moments: [Duration]) async -> Bool {
      await agents.wait { agents.clock.deadlines == moments }
      return agents.clock.deadlines == moments
    }
    await agents.hear(.asks())
    #expect(await sleeps(until: []))
    for percent in 20..<30 {
      await agents.hear(measured(percent, 20))
      await agents.pass(.seconds(1))
    }
    #expect(await sleeps(until: [.seconds(609)]))
    await agents.pass(.seconds(50))
    await agents.hear(measured(72, 20))
    #expect(await sleeps(until: [.seconds(660)]))
    // Woken early, as the wall's clock was set back, it sleeps on.
    agents.sleeps(.seconds(-5))
    agents.clock.move(to: .seconds(660))
    await agents.store.receive(\.timePassed)
    #expect(await sleeps(until: [.seconds(665)]))
    await agents.pass(.seconds(600))
    #expect(await sleeps(until: [.seconds(2 * 3600 + 5)]))
    await agents.hear(measured(nil, nil))
    await agents.pass(.seconds(3 * 86400))
    #expect(await sleeps(until: []))
  }

  /// Neither a line nor a marker outlives the feature, and it comes back without its markers.
  @Test(.timeLimit(.minutes(10)))
  func removedItLeavesNothing() async {
    await agents.hear(.began)
    await agents.hear(measured(72, 20))
    await passes("limit")
    await agents.hear(measured(72, 91))
    #expect(agents.markers != nil && !agents.lines.isEmpty)
    await agents.store.send(.stopped)
    #expect(agents.store.state.cards["agents"] == nil && agents.markers == nil)
    await agents.wait { agents.clock.deadlines.isEmpty }
    #expect(agents.clock.deadlines.isEmpty)
    await agents.store.send(.started)
    #expect(agents.markers == nil && agents.lines.map(\.id) == ["limit"])
  }
}
