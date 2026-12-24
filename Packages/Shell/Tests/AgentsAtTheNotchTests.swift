// A build without Agents, as any feature can be removed, leaves this out.
#if canImport(FeatureAgents)
  import ComposableArchitecture
  import Foundation
  import Testing
  import VortexCore
  import VortexPlatform

  @testable import FeatureAgents
  @testable import VortexShell

  /// Agents with the shell's own rules for cards, as in the app: what Claude's chats say goes in, what stands at the notch
  /// comes out. Each half has tests of its own; here is what shows only between the two.
  @MainActor
  struct AgentsAtTheNotchTests {
    let notch = JoinedNotch()

    /// He answers in an old terminal, which never tells of it: nothing may light up later, whether he stays or goes.
    @Test
    func whatIsAnsweredInAnOldTerminalLeavesNoMark() async {
      let old = Chat(id: "a", folder: "vortex", home: .app(JoinedNotch.iTerm), hasMod: false)
      await notch.bring(forward: JoinedNotch.iTerm.bundleID)
      await notch.hear(.waits(.command("swift test", reason: nil)), from: old)
      await notch.pass(.seconds(60))
      #expect(notch.inSight == nil && notch.mark == nil)
      await notch.bring(forward: "com.apple.Safari")
      await notch.pass(.seconds(60))
      #expect(notch.inSight == nil && notch.mark == nil)
      // The next one finds him elsewhere: it comes out, and goes as he comes to the terminal.
      await notch.hear(.goesOn, from: old)
      await notch.hear(.waits(.tool("github")), from: old)
      await notch.pass(.seconds(2))
      #expect(notch.inSight == "a/wait-2")
      await notch.bring(forward: JoinedNotch.iTerm.bundleID)
      await notch.bring(forward: "com.apple.Safari")
      await notch.pass(.seconds(60))
      #expect(notch.inSight == nil && notch.mark == nil)
    }

    /// What holds Claude's work up waits for as long as it takes; once its chat sleeps nobody there would hear the answer,
    /// and it ends like any other question, after an hour at the Mac.
    @Test
    func aQuestionNobodyCanAnswerAnyMoreEnds() async {
      await notch.hear(.asks(isBlocking: true), from: .claude("a"))
      await notch.hear(.asks(isBlocking: true), from: .claude("b"))
      await notch.pass(.seconds(900))
      #expect(notch.mark == 2)
      await notch.hear(.asleep, from: .claude("a"))
      await notch.pass(.seconds(2699))
      #expect(notch.mark == 2)
      await notch.pass(.seconds(1))
      #expect(notch.mark == 1)
      await notch.pass(.seconds(72 * 3600))
      #expect(notch.mark == 1)
    }

    /// Vortex has just started and hasn't seen him write yet. The Claude app comes forward with one of its chats, and
    /// nobody knows with which: no question goes, but the one he answers there.
    @Test
    func theAppComingForwardEndsNoOtherChatsQuestion() async {
      await notch.bring(forward: "com.apple.Safari")
      await notch.hear(.asks(), from: .claude("a"))
      await notch.hear(.asks("Delete the branch?"), from: .claude("b"))
      await notch.pass(.seconds(2))
      #expect(notch.inSight == "a/question-1" && notch.count == 2)
      await notch.bring(forward: ClaudeFinder.appID)
      await notch.pass(.seconds(2))
      #expect(notch.inSight == "a/question-1" && notch.count == 2)
      await notch.hear(.wrote, from: .claude("a"))
      #expect(notch.inSight == "b/question-1" && notch.count == 1)
      // From now on the app shows the chat he wrote to: the other's still waits.
      await notch.bring(forward: "com.apple.Safari")
      await notch.bring(forward: ClaudeFinder.appID)
      #expect(notch.inSight == "b/question-1")
    }

    /// One chat asks, and one of its agents stands still at a prompt: a press answers only what it was drawn for.
    @Test
    func aPressAnswersItsOwnCard() async {
      await notch.hear(.asks(number: 7), from: .claude("a"))
      await notch.hear(.waits(.question("Which color?", count: 1)), from: .claude("a"))
      await notch.pass(.seconds(2))
      #expect(notch.inSight == "a/question-1" && notch.count == 2)
      // So would a numbered button on the other card be heard.
      await notch.tell(.pressed(card: "a/wait-2", button: "1"))
      #expect(notch.sent.isEmpty && notch.inSight == "a/question-1")
      await notch.press("1")
      #expect(notch.sent == ["a 7 [1]"] && notch.inSight == "a/wait-2" && notch.count == 1)
      // The next card has only just come: this click was still meant for the first.
      await notch.press("open")
      #expect(notch.inSight == "a/wait-2")
      await notch.pass(.seconds(1))
      await notch.press("open")
      #expect(notch.sent == ["a 7 [1]"] && notch.inSight == nil && notch.mark == 1)
      await notch.hear(.goesOn, from: .claude("a"))
      #expect(notch.mark == nil)
    }

    /// What he writes reaches the chat it was written for; refused, it comes back to be copied, and lasts until then.
    @Test(arguments: [true, false])
    func hisWordsReachTheirChatOrComeBack(isTaken: Bool) async {
      notch.takesAnswers.setValue(isTaken)
      await notch.hear(.asks(number: 7), from: .claude("a"))
      await notch.hear(.asks("Delete the branch?", number: 3), from: .claude("b"))
      await notch.pass(.seconds(2))
      await notch.press("write")
      await notch.pass(.seconds(1))
      await notch.write("Лише main")
      #expect(notch.sent == ["a 7 Лише main"])
      await notch.pass(.seconds(2))
      #expect(notch.inSight == "b/question-1" && notch.count == (isTaken ? 1 : 2))
      // A turn that began by itself takes no words along.
      await notch.hear(.began, from: .claude("a"))
      await notch.pass(.seconds(4 * 3600))
      #expect(notch.mark == (isTaken ? nil : 1))
    }

    /// "Open chat" ends a question that was only to be seen, but not his words: they wait in the mark, whether he hasn't sent
    /// them yet or the chat didn't take them.
    @Test(arguments: [true, false])
    func theWayToTheChatKeepsHisWords(isSent: Bool) async {
      notch.takesAnswers.setValue(false)
      await notch.hear(.asks(number: 7), from: .claude("a"))
      await notch.pass(.seconds(2))
      await notch.press("write")
      await notch.pass(.seconds(1))
      await notch.write("Лише main", isSent: isSent)
      await notch.pass(.seconds(2))
      await notch.press("open")
      #expect(notch.inSight == nil && notch.mark == 1)
      await notch.clickTheMark()
      #expect(notch.draft == "Лише main")
    }

    /// A hook of his own held them up, so he was told that they didn't get through, and then they did. Nothing is left of
    /// them, in sight or in the mark, nor beside the next question.
    @Test(arguments: [2, 30])
    func wordsThatGetThroughLateLeaveNothing(seconds: Int) async {
      notch.takesAnswers.setValue(false)
      await notch.hear(.asks(number: 7), from: .claude("a"))
      await notch.pass(.seconds(2))
      await notch.press("write")
      await notch.pass(.seconds(1))
      await notch.write("Лише main")
      await notch.pass(.seconds(seconds))
      #expect(seconds == 2 ? notch.draft == "Лише main" : notch.mark == 1)
      await notch.hear(.took(7), from: .claude("a"))
      await notch.hear(.began, from: .claude("a"))
      #expect(notch.inSight == nil && notch.mark == nil)
      await notch.hear(.asks("Merge it?", number: 8), from: .claude("a"))
      await notch.pass(.seconds(2))
      #expect(notch.inSight != nil && notch.count == 1)
    }

    /// Claude asks, and suggests a task beside it. He answers both: the second while the chat works on the first.
    @Test
    func aQuestionAndThenTheTaskBesideIt() async {
      let question = Question(number: 7, title: "What next?", answers: ["Push", "Not yet"], isBlocking: false)
      let task = SuggestedTask(number: 6, title: "Tidy up", prompt: "Remove what nobody uses.")
      await notch.hear(.ended(TurnEnd(isAnswer: true, question: question, text: "", runningAgents: 0, tasks: [task], number: 7)), from: .claude("a"))
      await notch.pass(.seconds(2))
      #expect(notch.inSight == "a/question-1" && notch.count == 2)
      await notch.press("0")
      await notch.hear(.began, from: .claude("a"))
      await notch.pass(.seconds(1))
      #expect(notch.inSight == "a/task-2" && notch.sent == ["a 7 [0]"])
      await notch.press("0")
      #expect(notch.sent == ["a 7 [0]", "a 6 " + OfferedTask(card: "", task: task).words[0]] && notch.inSight == nil && notch.mark == nil)
    }

    /// Without any it is over: he sees it there.
    @Test
    func theWayToTheChatEndsWhatWasOnlyToBeSeen() async {
      await notch.hear(.asks(), from: .claude("a"))
      await notch.pass(.seconds(2))
      await notch.press("open")
      #expect(notch.inSight == nil && notch.mark == nil)
    }

    /// A chat closes and is resumed under the same id. What he wrote for its last question doesn't go to the next one: it
    /// stands beside that, for him to copy.
    @Test
    func aChatThatComesBackGetsNoWordsOfBefore() async {
      await notch.hear(.asks("Delete the old branch?"), from: .claude("a"))
      await notch.pass(.seconds(2))
      await notch.press("write")
      await notch.pass(.seconds(1))
      await notch.write("Так, видаляй", isSent: false)
      await notch.pass(.seconds(21))
      await notch.hear(.closed, from: .claude("a"))
      await notch.hear(.asks("Push to production?"), from: .claude("a"))
      await notch.pass(.seconds(2))
      #expect(notch.inSight == "a/question-2" && notch.draft == "" && notch.count == 2)
    }

    /// The word at the threshold passes once, and only then its marker is there; once the limit is used up, one word more.
    /// The marker goes five minutes after the work, by itself.
    @Test
    func aLimitPassesByAndLeavesItsMarker() async {
      await notch.hear(.began, from: .claude("a"))
      await notch.hear(.measured(fiveHour: 72), from: .claude("a"))
      await notch.pass(.seconds(1))
      #expect(notch.line?.id == "limit" && notch.ears.isEmpty)
      await notch.pass(.seconds(6))
      #expect(notch.line == nil && notch.ears == [.text("5h 72%")])
      await notch.hear(.measured(fiveHour: 100), from: .claude("a"))
      #expect(notch.line == nil && notch.ears == [.text("5h 100%")])
      await notch.hear(.failed(.limit), from: .claude("a"))
      await notch.pass(.seconds(1))
      #expect(notch.line?.id == "limit-out")
      await notch.pass(.seconds(10))
      #expect(notch.line == nil && notch.mark == nil && notch.ears == [.text("5h 100%")])
      await notch.pass(.seconds(288))
      #expect(!notch.ears.isEmpty)
      await notch.pass(.seconds(1))
      #expect(notch.ears.isEmpty)
    }

    /// He hides what a chat waits for, and again as the mark has brought it back: he'll see to it in the chat. Nothing at
    /// the notch is left of it, nor the marker of a limit, for however long the chat waits.
    @Test
    func whatHeHidesTwiceLeavesNothing() async {
      await notch.hear(.began, from: .claude("a"))
      await notch.hear(.measured(fiveHour: 72), from: .claude("a"))
      await notch.pass(.seconds(7))
      await notch.hear(.waits(.command("make", reason: nil)), from: .claude("a"))
      await notch.pass(.seconds(2))
      #expect(notch.inSight == "a/wait-1" && notch.ears == [.text("5h 72%")])
      await notch.hide()
      #expect(notch.inSight == nil && notch.mark == 1)
      await notch.clickTheMark()
      await notch.pass(.seconds(1))
      await notch.hide()
      #expect(notch.inSight == nil && notch.mark == nil)
      await notch.pass(.seconds(300))
      #expect(notch.ears.isEmpty)
    }

    /// He comes back to what is true then: the newest number, or nothing once the limit has started over.
    @Test
    func theWordAboutALimitWaitsForHim() async {
      await notch.hear(.began, from: .claude("a"))
      await notch.goAway()
      await notch.hear(.measured(fiveHour: 72), from: .claude("a"))
      await notch.pass(.seconds(3600))
      await notch.hear(.measured(fiveHour: 88), from: .claude("a"))
      await notch.pass(.seconds(600))
      #expect(notch.line == nil && notch.ears.isEmpty)
      await notch.comeBack()
      await notch.pass(.seconds(2))
      #expect(notch.line?.title.contains("88") == true)
      await notch.pass(.seconds(5))
      #expect(notch.ears == [.text("5h 88%")])
      await notch.goAway()
      await notch.hear(.measured(week: 95), from: .claude("a"))
      await notch.pass(.seconds(8 * 3600))
      await notch.comeBack()
      await notch.pass(.seconds(10))
      #expect(notch.line == nil && notch.ears.isEmpty)
    }

    /// From what a hook of Claude Code asks to the word it gets: none before all of the command was in sight, then one for
    /// that very request. The same command once more is another request, to be read and answered anew.
    @Test
    func aCommandIsAllowedOnceItWasRead() async throws {
      let ask = Ask(tool: "Bash", input: ["command": (1...60).map { "echo \($0)" }.joined(separator: "\n")])
      var request = try #require(ask.request)
      var decided: [String] = []
      for number in [41, 42] {
        request.number = number
        await notch.hear(.waits(request.prompt, request), from: .claude("a"))
        await notch.pass(.seconds(2))
        let card = notch.inSight
        await notch.press("allow")
        #expect(notch.decided == decided && card != nil && notch.inSight == card)
        await notch.read()
        await notch.press("allow")
        decided.append("\(number) allow")
        #expect(notch.decided == decided && notch.inSight == nil)
        await notch.hear(.goesOn, from: .claude("a"))
      }
    }

    /// Claude asks three things at once: each answer brings the next one, and the hook that waits gets them together.
    @Test
    func questionsAskedTogetherAreAnsweredOneAfterAnother() async throws {
      let options = ["S", "M", "L"].map { ["label": $0] }
      let questions: [[String: Any]] = ["Size?", "Which sizes?", "Another size?"].map {
        ["question": $0, "options": options, "multiSelect": $0 == "Which sizes?"]
      }
      var request = try #require(Ask(tool: "AskUserQuestion", input: ["questions": questions]).request)
      request.number = 41
      await notch.hear(.waits(request.prompt, request), from: .claude("a"))
      await notch.pass(.seconds(2))
      #expect(notch.inSight == "a/wait-1" && notch.count == 3)
      await notch.press("1")
      await notch.pass(.seconds(1))
      for button in ["answer", "2", "0"] { await notch.press(button) }
      #expect(notch.inSight == "a/wait-2" && notch.count == 2)
      await notch.press("answer")
      await notch.pass(.seconds(1))
      #expect(notch.inSight == "a/wait-3" && notch.count == 1 && notch.decided == [])
      await notch.press("0")
      let answers = Decision.answers([Answer(options: [1]), Answer(options: [0, 2]), Answer(options: [0])])
      #expect(notch.decided == ["41 \(answers)"] && notch.inSight == nil && notch.mark == nil)
    }
  }

  /// Whatever stands in a box that he may allow, it is there as soon as plain code of the most lines: what is drawn slowly the
  /// bridge leaves to the chat.
  @MainActor
  struct SlowLettersTests {
    let layout = NotchCardLayoutTests()

    /// From the text to the drawing.
    func time(_ text: String) -> Duration {
      let card = layout.permission(text.split(separator: "\n").map(String.init))
      return (0..<2).map { _ in
        ContinuousClock().measure { NotchCardLayoutTests.Shown(layout.content(card), at: layout.place).panel.contentView?.displayIfNeeded() }
      }.min() ?? .zero
    }

    @Test
    func whatHeMayAllowIsDrawnAtOnce() {
      let code = time(String(repeating: "    let value = try await store.load(\"settings\")\n", count: 200))
      for letter in ["😀", "👍🏽", "🇺🇦", "கொ", "မြွှာ", "क्षि", "𓀀", "界"] {
        func text(_ count: Int) -> String { String(repeating: letter, count: count) }
        // The most of them that he may allow: in one line, where they are slowest.
        var (most, more) = (1, 20_001)
        while more - most > 1 {
          let count = (most + more) / 2
          if Ask(tool: "Bash", input: ["command": text(count)]).request?.lines == nil { more = count } else { most = count }
        }
        // Twice, as the Mac may be busier by now.
        guard time(text(most)) < code * 2 else {
          Issue.record("\(most) of \(letter)")
          return
        }
      }
    }
  }

  /// The feature's store and the shell's rules on one clock. The test stands for the chats and for a person who sits at
  /// the Mac and neither types nor points at the notch.
  @MainActor
  final class JoinedNotch {
    static let iTerm = AppInfo(bundleID: "com.googlecode.iterm2", name: "iTerm2")

    private let agents: StoreOf<AgentsFeature>
    private var shell = NotchCardsFeature.State()
    private var person = Person()
    private let time = LockIsolated(Duration.zero)
    private let frontApp = LockIsolated<String?>(nil)
    private let answers = LockIsolated<[String]>([])
    private let decisions = LockIsolated<[String]>([])
    /// Whether the chats take what he answers.
    let takesAnswers = LockIsolated(true)

    init() {
      agents = Store(initialState: AgentsFeature.State(isRunning: true)) {
        AgentsFeature()
      } withDependencies: { [time, frontApp, answers, decisions, takesAnswers] in
        $0.defaultInMemoryStorage = InMemoryStorage()
        $0.defaultFileStorage = .inMemory
        $0.awakeTime = { time.value }
        $0.continuousClock = NobodySleeps()
        $0.date = DateGenerator { Self.start + time.value / .seconds(1) }
        $0.activeAppClient.frontmost = { frontApp.value }
        $0.appsClient.open = { _, _ in }
        $0.agentsBridge.answer = { chat, question, answer in
          answers.withValue { $0.append("\(chat) \(question) " + (answer.words ?? "\(answer.options)")) }
          return takesAnswers.value
        }
        $0.agentsBridge.decide = { request, decision in decisions.withValue { $0.append("\(request) \(decision)") } }
      }
    }

    // MARK: At the notch

    /// The request on the card, and how many there are on it.
    var inSight: String? { shell.inSight?.id }
    var count: Int? { shell.position?.count }
    /// What he has written on it.
    var draft: String? { shell.open.flatMap { shell.requests[id: $0.inSight]?.draft } }
    /// How many wait in the mark.
    var mark: Int? { shell.mark?.count }
    var line: NotchLine? { shell.openLine.flatMap { shell.news[id: $0.id]?.line } }
    /// The markers in both ears.
    var ears: [NotchIndicator.Item] {
      agents.state.indicators[AgentsFeature.id].map { $0.leading + $0.trailing } ?? []
    }
    /// The answers that went to the chats: "<chat> <question's number> <the answer>".
    var sent: [String] { answers.value }
    /// What the hooks that wait got: "<request's number> <decision>".
    var decided: [String] { decisions.value }

    // MARK: What happens

    func hear(_ kind: ChatEvent.Kind, from chat: Chat) async {
      await agents.send(.heard(ChatEvent(chat: chat, kind: kind))).finish()
      await take(.cardsChanged(agents.state.cards, stopped: []))
    }

    /// The feature hears what became of a card.
    func tell(_ answer: NotchCardAnswer) async {
      await agents.send(.notch(answer)).finish()
      await take(.cardsChanged(agents.state.cards, stopped: []))
    }

    func bring(forward app: String) async {
      frontApp.setValue(app)
      await take(.frontAppChanged(app))
    }

    /// A click on a button of the card in sight.
    func press(_ button: String) async {
      guard let card = shell.open?.inSight else { return }
      await take(.buttonPressed(card, button: button))
    }

    /// The end of the box in sight shows.
    func read() async {
      guard let card = shell.open?.inSight, let box = shell.inSight?.box else { return }
      await take(.boxRead(card, box))
    }

    func hide() async {
      guard let card = shell.open?.inSight else { return }
      await take(.hidePressed(card))
    }

    func clickTheMark() async { await take(.markPressed) }

    /// He writes on the line of the card in sight, and presses Return or leaves it there.
    func write(_ text: String, isSent: Bool = true) async {
      guard let card = shell.open?.inSight else { return }
      await take(.typed(card, text))
      await take(isSent ? .buttonPressed(card, button: "write") : .writingEnded)
    }

    /// Nobody touches the Mac, for long enough.
    func goAway() async {
      person.presence = .longAway
      await take(.personRead(person))
    }

    func comeBack() async {
      person.presence = .here
      await take(.personRead(person))
    }

    /// Time passes, and both look at their rules whenever one of them waits for it.
    func pass(_ duration: Duration) async {
      let end = time.value + duration
      while let next = [shell.nextLook, wakes].compactMap({ $0 }).min(), next <= end {
        let isForAgents = next == wakes
        time.setValue(max(next, time.value))
        if isForAgents {
          await agents.send(.timePassed).finish()
          await take(.cardsChanged(agents.state.cards, stopped: []))
        } else {
          await take(.timePassed)
        }
      }
      time.setValue(end)
    }

    /// When the feature looks at the time again.
    private var wakes: Duration? {
      agents.state.nextChange(after: Self.start + time.value / .seconds(1))
        .map { .seconds($0.timeIntervalSince(Self.start)) }
    }

    fileprivate nonisolated static let start = Date(timeIntervalSince1970: 1_766_400_000)

    /// As the shell's reducer does, whose effects only carry this out.
    private func take(_ action: NotchCardsFeature.Action) async {
      shell.take(action, at: time.value)
      shell.settle(at: time.value)
      if shell.pace != nil, !shell.isPersonRead {
        shell.take(.personRead(person), at: time.value)
        shell.settle(at: time.value)
      }
      let answers = shell.answers
      shell.answers = []
      for answer in answers { await tell(answer.answer) }
    }
  }

  /// `pass` comes to every moment itself: an effect that would sleep until then just ends.
  private struct NobodySleeps: Clock {
    var now: ContinuousClock.Instant { .now }
    var minimumResolution: Duration { .zero }

    func sleep(until deadline: ContinuousClock.Instant, tolerance: Duration?) async throws { throw CancellationError() }
  }

  extension Chat {
    fileprivate static func claude(_ id: String) -> Chat {
      Chat(id: id, folder: "vortex", home: .claudeApp, hasMod: true)
    }
  }

  extension ChatEvent.Kind {
    /// A turn ends with the box of the Claude app.
    fileprivate static func asks(_ title: String = "Push two commits?", number: Int = 1, isBlocking: Bool = false) -> Self {
      let question = Question(number: number, title: title, answers: ["Push", "Not yet"], isBlocking: isBlocking)
      return .ended(TurnEnd(isAnswer: true, question: question, text: "", runningAgents: 0, number: number))
    }

    /// Both start over five hours after the clock did, long before the week usually does.
    fileprivate static func measured(fiveHour: Int? = nil, week: Int? = nil) -> Self {
      func limit(_ percent: Int?) -> Measure.Limit? {
        percent.map { .init(percent: $0, resetsAt: JoinedNotch.start + 5 * 3600) }
      }
      return .measured(Measure(fiveHour: limit(fiveHour), week: limit(week)))
    }
  }
#endif
