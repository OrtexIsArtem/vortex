import ComposableArchitecture
import Testing
import VortexCore
import VortexPlatform

@testable import FeatureAgents

/// A chat that stands still until the person answers in it: a card that says what for and leads there.
@MainActor
struct WaitTests {
  let agents = AgentsHarness()

  @Test
  func everyWaitHasItsTitle() async {
    let prompts: [Prompt] = [
      .command("swift test", reason: nil), .file("Login.swift"), .page("https://x.y"), .tool("github"),
      .plan("# Fix it\n\n1. Read"), .question("Which color?", count: 1), .question("Which size?", count: 3),
      .form(server: "github", message: "Which account?", isSignIn: false),
      .form(server: "github", message: nil, isSignIn: true), .other, .read("Login.swift"), .write("Login.swift"), .search("swift"),
    ]
    for (index, prompt) in prompts.enumerated() {
      await agents.hear(.waits(prompt), from: .test("\(index)"))
    }
    let cards = agents.cards
    #expect(cards.count == prompts.count && Set(cards.map(\.title)).count == prompts.count)
    #expect(cards.allSatisfy { $0.buttons.map(\.id) == ["open"] && $0.buttons.first?.kind == .open })
    // Claude's own question is the title, and so are the names of what it wants to use.
    #expect([1, 10, 11].allSatisfy { cards[$0].title.contains("Login.swift") })
    #expect(cards[3].title.contains("github"))
    #expect(cards[5].title == "Which color?" && cards[6].title == "Which size?")
    // Under it what one should know before going there: several questions say so.
    #expect(cards.map(\.text).enumerated().filter { $0.element == nil }.map(\.offset) == [1, 3, 5, 8, 9, 10, 11])
    #expect(cards[0].text == "swift test" && cards[2].text == "https://x.y" && cards[7].text == "Which account?")
    #expect(cards[12].text == "swift")
    #expect(cards[4].text == "Fix it")
  }

  /// By its heading, as the app calls it, or without one by its first lines.
  @Test(arguments: [
    ("# Fix the login\n\n## Context\n\nThe tests need a clock.", "Fix the login"), ("\n---\n## Fix the *login*\n\n", "Fix the login"),
    ("The tests need a **clock**.\n \n1. Give them one\n# Then\n2. Run them", "The tests need a clock.\nGive them one\nThen"),
    ("#hash is no heading\nRead", "#hash is no heading\nRead"),
  ])
  func aPlanSaysWhatItIs(plan: String, text: String) async {
    await agents.hear(.waits(.plan(plan)))
    #expect(agents.cards.map(\.text) == [text])
  }

  /// Why Claude wants to run it says more than the command.
  @Test
  func theReasonComesBeforeTheCommand() async {
    await agents.hear(.waits(.command("swift test --filter Login", reason: "Run the login tests")))
    #expect(agents.cards.map(\.text) == ["Run the login tests"])
  }

  @Test(arguments: [ChatEvent.Kind.goesOn, .asleep, .closed])
  func itGoesAsTheChatGoesOn(event: ChatEvent.Kind) async {
    await agents.hear(.waits(.tool("github")))
    #expect(agents.cards.map(\.id) == ["a/wait-1"])
    await agents.hear(event)
    #expect(agents.cards.isEmpty)
  }

  /// An agent in the background waits on, whatever happens in the chat itself.
  @Test(arguments: [ChatEvent.Kind.wrote, .began, .stopped, .says(), .says(agents: 1), .asks(), .failed(.overloaded)])
  func anAgentsRequestOutlivesTheTurn(event: ChatEvent.Kind) async {
    await agents.hear(.waits(.test(1)))
    await agents.hear(event)
    #expect(agents.cards.contains { $0.id == "a/wait-1" })
    await agents.press("allow", on: "a/wait-1")
    #expect(agents.decisions.value == ["1 allow"])
  }

  /// The mod says at once that the chat waits, the hook what for, one just before or after the other.
  @Test
  func moreKnownIsTheSameCard() async {
    let command = Prompt.command("touch a.txt", reason: nil)
    await agents.hear(.waits(.other))
    await agents.hear(.waits(command))
    await agents.hear(.waits(.other))
    #expect(agents.cards.map(\.id) == ["a/wait-1"] && agents.cards.first?.text == "touch a.txt")
    // Once the shell has ended it, nothing more is known of it either.
    await agents.store.send(.notch(.ended(card: "a/wait-1")))
    await agents.hear(.waits(command))
    #expect(agents.cards.isEmpty)
    // Another prompt is another wait, also if nobody said that the first is over.
    await agents.hear(.waits(.command("rm a.txt", reason: nil)))
    #expect(agents.cards.map(\.id) == ["a/wait-2"])
    await agents.hear(.goesOn)
    await agents.hear(.waits(command))
    #expect(agents.cards.map(\.id) == ["a/wait-3"])
  }

  // MARK: - Answered at the notch

  /// The title asks, why Claude wants it stands under that, and the frame has all of it, word for word.
  @Test
  func aPermissionHasItsCard() async {
    let prompts: [Prompt] = [
      .command("git push", reason: "Publish the fix"), .command("ls", reason: nil), .file("Login.swift"), .page("https://x.y"), .tool("github"),
    ]
    for (index, prompt) in prompts.enumerated() {
      await agents.hear(.waits(.test(index + 1, prompt, lines: ["line \(index)"])), from: .test("\(index)"))
      await agents.hear(.waits(prompt), from: .test("the same \(index)"))
    }
    let cards = agents.cards.filter { !$0.id.hasPrefix("the same") }
    #expect(cards.map(\.title) == agents.cards.filter { $0.id.hasPrefix("the same") }.map(\.title))
    #expect(cards.map(\.text) == ["Publish the fix", nil, nil, nil, nil])
    #expect(cards.map(\.box) == prompts.indices.map { NotchCard.Box(lines: [.init(text: "line \($0)")]) })
    #expect(cards.allSatisfy { $0.buttons.map(\.id) == ["deny", "allow", "open"] && $0.buttons.map(\.kind) == [.other, .main, .open] })
    #expect(cards.allSatisfy { $0.life == .untilAnswered && $0.rows.isEmpty })
  }

  /// The app's own tools ask in words of their own, and what the title says already doesn't stand there again.
  @Test
  func theAppsToolsHaveTheirCards() async {
    let tools: [AppsTool] = [.letIntoFolder, .moveChat, .archiveChat, .deleteChats, .stopChat]
    for (index, tool) in tools.enumerated() {
      await agents.hear(.waits(.test(index + 1, .app(tool), lines: ["/Users/me/notes"])), from: .test("\(index)"))
    }
    await agents.hear(.waits(.test(6, .app(.letIntoFolder), lines: [])), from: .test("no path"))
    let cards = agents.cards
    #expect(Set(cards.map(\.title)).count == tools.count && cards[5].title == cards[0].title)
    #expect(cards.prefix(5).allSatisfy { $0.text == nil && $0.box?.lines.map(\.text) == ["/Users/me/notes"] })
    // Which folder he says only once he has allowed it.
    #expect(cards[5].text != nil && cards[5].box == nil && cards[5].buttons.map(\.id) == ["deny", "allow", "open"])
  }

  /// A new file is made, one that is there is replaced, and any other tool changes it. It is so also once an answer was lost.
  @Test
  func theTitleSaysWhatBecomesOfTheFile() async {
    var titles: [String] = []
    for isNew in [nil, true, false] {
      var request = Request.test(1, .write("users.txt"))
      request.isNew = isNew
      await agents.hear(.waits(request))
      titles.append(agents.cards[0].title)
      await agents.press("allow", on: agents.cards[0].id)
      await agents.clock.advance(by: .seconds(2))
      await agents.store.receive(\.waitTimedOut)
      #expect(agents.cards[0].title != titles.last && agents.cards[0].text == titles.last)
      await agents.hear(.goesOn)
    }
    #expect(Set(titles).count == 3 && titles.allSatisfy { $0.contains("users.txt") })
  }

  /// A click on an option answers, and so do his own words.
  @Test
  func aQuestionHasItsOptionsAsRows() async {
    var question = Request.Question.test("Which color?", "Blue", "Red", "Green")
    (question.options[0].text, question.options[1].sample) = ("Calm", ["+--+", "|  |"])
    await agents.hear(.waits(.asks(1, question)))
    await agents.hear(.waits(.question("Which color?", count: 1)), from: .test("b"))
    let cards = agents.cards
    #expect(cards[0].title == "Which color?" && cards[0].text == nil && cards[0].box == nil)
    #expect(cards[0].rows == [
      .init(id: "0", title: "Blue", detail: "Calm"), .init(id: "1", title: "Red", sample: ["+--+", "|  |"]), .init(id: "2", title: "Green"),
    ])
    #expect(cards.map { $0.buttons.map(\.kind) } == [[.open, .write], [.open]] && !cards[0].takesSeveral)
    #expect(cards[0].buttons[0].title == cards[1].buttons[0].title)
  }

  /// Those that Claude asks together are a card each, all there at once, and Claude reads the answers together: not before
  /// the last one is in.
  @Test
  func severalQuestionsAreAnsweredTogether() async {
    await agents.hear(.waits(.question("Which size?", count: 3)))
    #expect(agents.cards.map(\.id) == ["a/wait-1"] && agents.cards.first?.rows == [])
    let request = Request.asks(
      7, .test("Which size?", "S", "M"), .test("Which colors?", "Red", "Blue", "Green", takesSeveral: true), .test("Which shape?", "Round", "Flat")
    )
    for _ in 1...2 { await agents.hear(.waits(request)) }
    #expect(agents.cards.map(\.id) == ["a/wait-1", "a/wait-2", "a/wait-3"] && agents.cards.map(\.title) == request.questions.map(\.title))
    #expect(agents.cards.map(\.takesSeveral) == [false, true, false] && agents.cards.allSatisfy { $0.life == .untilAnswered && $0.text == nil })
    #expect(agents.cards.map { $0.buttons.map(\.kind) } == [[.open, .write], [.open, .write, .main], [.open, .write]])
    // In the list the chat leads to the first of them.
    await agents.store.send(.chatsTapped)
    #expect(agents.cards.last?.rows.map(\.opens) == ["a/wait-1"])
    await agents.store.send(.chatsTapped)
    await agents.press("1", on: "a/wait-1")
    await agents.write("Oval", on: "a/wait-3")
    #expect(agents.cards.map(\.id) == ["a/wait-2"] && agents.decisions.value == [])
    // What the others know by now stays, also when the chat says once more that it waits.
    await agents.hear(.waits(request))
    #expect(agents.cards.map(\.id) == ["a/wait-2"])
    await agents.choose(["0", "2"], "and gold", on: "a/wait-2")
    #expect(agents.cards.isEmpty && agents.decisions.value == ["7 1|0,2+and gold|Oval"])
  }

  /// Answered in the chat, or put away for good here: Claude takes no half of the answers.
  @Test(arguments: [false, true])
  func theyGoTogether(isAnsweredThere: Bool) async {
    await agents.hear(.waits(.asks(7, .test("Which size?", "S", "M"), .test("Which color?", "Red", "Blue"))))
    await agents.press("1", on: "a/wait-1")
    if isAnsweredThere { await agents.hear(.goesOn) } else { await agents.store.send(.notch(.ended(card: "a/wait-2"))) }
    #expect(agents.cards.isEmpty && agents.decisions.value == [])
    // The next ones are other cards, and nothing of the old answers is in theirs.
    await agents.hear(.waits(.asks(8, .test("Which size?", "S", "M"), .test("Which color?", "Red", "Blue"))))
    #expect(agents.cards.map(\.id) == ["a/wait-3", "a/wait-4"])
    await agents.press("0", on: "a/wait-4")
    #expect(agents.cards.map(\.id) == ["a/wait-3"] && agents.decisions.value == [])
  }

  /// Once for all of them, with all that he has written.
  @Test
  func lostAnswersAreSaidOnce() async {
    await agents.hear(.waits(.asks(7, .test("Which size?", "S", "M"), .test("Which color?", "Red", "Blue"), .test("Which shape?", "Round", "Flat"))))
    await agents.write("Oval", on: "a/wait-3")
    await agents.press("1", on: "a/wait-1")
    await agents.write("Gold", on: "a/wait-2")
    await agents.clock.advance(by: .seconds(2))
    await agents.store.receive(\.waitTimedOut)
    let card = agents.cards.first
    #expect(agents.cards.map(\.id) == ["a/wait-4"] && card?.draft == "Gold\nOval" && card?.text != nil && card?.rows == [])
  }

  /// The marks round a word are for the eye. In a frame every letter counts.
  @Test
  func onlyAQuestionLosesItsMarks() async {
    let question = Prompt.question("Where is `agents.json`?", count: 1)
    var asked = Request.Question.test("Where is `agents.json`?", "In `DataFolder`", "Nowhere")
    (asked.options[0].text, asked.options[0].sample) = ("With the **others**\nAs `src/**/x/**`", ["`a`"])
    await agents.hear(.waits(.asks(1, asked)), from: .test("a"))
    await agents.hear(.waits(question), from: .test("b"))
    await agents.hear(.waits(.test(2, .command("echo `a`", reason: nil), lines: ["echo `a`"])), from: .test("c"))
    let cards = agents.cards
    #expect(cards.prefix(2).map(\.title) == ["Where is agents.json?", "Where is agents.json?"])
    #expect(cards[0].rows == [
      .init(id: "0", title: "In DataFolder", detail: "With the others\nAs src/**/x/**", sample: ["`a`"]), .init(id: "1", title: "Nowhere"),
    ])
    #expect(cards[2].box?.lines.map(\.text) == ["echo `a`"])
  }

  /// Nothing is allowed that the card didn't show, but anything can be refused. A plan is rejected, as the app calls it.
  @Test
  func whatTheCardCantShowCanBeRefused() async {
    let long = Request.test(1, .command("ls", reason: "Look around"), lines: nil), plan = Request.test(2, .plan("# Fix it"), lines: nil)
    for (chat, request) in [("a", long), ("b", plan)] { await agents.hear(.waits(request), from: .test(chat)) }
    let cards = agents.cards
    #expect(cards.allSatisfy { $0.buttons.map(\.id) == ["deny", "open"] && $0.buttons.map(\.kind) == [.other, .open] && $0.box == nil })
    #expect(cards.map(\.text) == ["Look around", "Fix it"] && cards[0].buttons[0].title != cards[1].buttons[0].title)
    for chat in ["a", "b"] { await agents.press("deny", on: chat + "/wait-1") }
    #expect(agents.decisions.value == ["1 deny", "2 deny"])
  }

  @Test
  func aDangerousCommandHasItsWarning() async {
    await agents.hear(.waits(.test(1, .command("sudo rm -rf x", reason: nil), lines: ["sudo rm -rf x"])))
    let words = agents.cards.first?.box?.warning ?? ""
    #expect(CommandHint.all(in: "sudo rm -rf x").map(\.title).allSatisfy(words.contains))
    // What stands in a file is no command.
    await agents.hear(.waits(.test(2, .file("clean.sh"), lines: ["sudo rm -rf x"])))
    #expect(agents.cards.count == 1 && agents.cards.first?.box?.warning == nil)
  }

  /// First the chat says that it waits, then what for, and once its hook waits too the card gets its buttons.
  @Test
  func theSameWaitGetsItsButtons() async {
    let command = Prompt.command("git push", reason: nil)
    await agents.hear(.waits(.other))
    await agents.hear(.waits(command))
    await agents.hear(.waits(.test(1, command)))
    #expect(agents.cards.map(\.id) == ["a/wait-1"] && agents.cards.first?.buttons.count == 3)
    await agents.hear(.waits(.test(1, command)))
    #expect(agents.cards.map(\.id) == ["a/wait-1"])
  }

  /// Whatever it says: a click on the first card can never answer the second request.
  @Test
  func anotherNumberIsAnotherCard() async {
    await agents.hear(.waits(.test(1)))
    await agents.hear(.waits(.test(2)))
    #expect(agents.cards.map(\.id) == ["a/wait-2"])
    await agents.press("allow", on: "a/wait-1")
    #expect(agents.decisions.value == [])
    // Its hook doesn't wait yet, and it is another one all the same.
    await agents.hear(.waits(Request.test(2).prompt))
    #expect(agents.cards.map(\.id) == ["a/wait-3"] && agents.cards.first?.buttons.count == 1)
  }

  @Test
  func eachAnswerNamesItsRequest() async {
    await agents.hear(.waits(.test(1)), from: .test("a"))
    await agents.hear(.waits(.test(2)), from: .test("b"))
    await agents.hear(.waits(.asks(3, .test("Which?", "One", "Two"))), from: .test("c"))
    await agents.press("deny", on: "b/wait-1")
    // It goes at once, whatever comes of it.
    #expect(agents.cards.map(\.id) == ["a/wait-1", "c/wait-1"])
    await agents.press("allow", on: "a/wait-1")
    await agents.press("1", on: "c/wait-1")
    #expect(agents.cards.isEmpty)
    #expect(agents.decisions.value == ["2 deny", "1 allow", "3 1"])
    // The way to the chat decides nothing, and leaves the card to the shell.
    await agents.hear(.waits(.test(4)))
    await agents.press("open", on: "a/wait-2")
    #expect(agents.decisions.value.count == 3 && agents.cards.map(\.id) == ["a/wait-2"])
  }

  /// The answers of Claude's question and those of what a chat waits for have the same names. Each goes where its card says,
  /// and one card takes one answer.
  @Test
  func aClickMeansTheCardItIsOn() async {
    await agents.hear(.asks())
    await agents.hear(.waits(.asks(7, .test("Which color?", "Red", "Blue"))))
    #expect(agents.cards.map(\.id) == ["a/question-1", "a/wait-2"])
    await agents.press("0", on: "a/question-1")
    await agents.reply(true)
    #expect(agents.answers.value == ["a 1 0"] && agents.decisions.value == [])
    await agents.press("1", on: "a/wait-2")
    await agents.press("0", on: "a/wait-2")
    #expect(agents.answers.value == ["a 1 0"] && agents.decisions.value == ["7 1"])
    // Nor does one that asks for a permission take an option, whatever comes from its card.
    await agents.hear(.waits(.test(8)))
    await agents.press("0", on: "a/wait-3")
    await agents.write("Yes", on: "a/wait-3")
    await agents.choose(["0"], on: "a/wait-3")
    #expect(agents.decisions.value == ["7 1"] && agents.cards.map(\.id) == ["a/wait-3"])
  }

  /// Nobody says that an answer got through; that the chat waits on shows that it didn't.
  @Test
  func stillWaitingAfterTwoSecondsItSaysSo() async {
    await agents.hear(.waits(.test(1)))
    let title = agents.cards.first?.title
    await agents.press("allow", on: "a/wait-1")
    await agents.clock.advance(by: .seconds(1.99))
    #expect(agents.cards.isEmpty)
    await agents.clock.advance(by: .seconds(0.01))
    await agents.store.receive(\.waitTimedOut)
    #expect(agents.cards.map(\.id) == ["a/wait-2"])
    #expect(agents.cards.first?.text == title && agents.cards.first?.box == nil)
    #expect(agents.cards.first?.buttons.map(\.id) == ["open"] && agents.cards.first?.life == .untilAnswered)
    // He answers in the chat.
    await agents.hear(.goesOn)
    #expect(agents.cards.isEmpty)
  }

  @Test(arguments: [ChatEvent.Kind.goesOn, .waits(.test(2)), .closed])
  func onceTheChatHasGoneOnNothingIsMissing(event: ChatEvent.Kind) async {
    await agents.hear(.waits(.test(1)))
    await agents.press("allow", on: "a/wait-1")
    await agents.clock.advance(by: .seconds(1))
    await agents.hear(event)
    let cards = agents.cards
    await agents.clock.advance(by: .seconds(1))
    await agents.store.receive(\.waitTimedOut)
    #expect(agents.cards == cards)
  }

  // MARK: - What the Claude app may be asking about

  /// The app is the one that shows the question, whatever chat stands in it.
  @Test(arguments: [AppsQuestion.site("example.com"), .folder("example.com"), .task("Look at example.com")])
  func theGuesssCard(question: AppsQuestion) async {
    await agents.hear(.mayAsk(question), from: .test("a"))
    await agents.hear(.mayAsk(question), from: .test("a"))
    let card = agents.cards.first
    #expect(agents.cards.count == 1 && card?.id == "a/guess-1" && card?.text?.contains("example.com") == true)
    #expect(card?.life == .untilSeen && card?.app == ClaudeFinder.appID && card?.buttons.map(\.id) == ["open"])
    await agents.hear(.mayAsk(nil), from: .test("a"))
    #expect(agents.cards.isEmpty)
    // Another one is another card.
    await agents.hear(.mayAsk(.site("swift.org")), from: .test("a"))
    #expect(agents.cards.map(\.id) == ["a/guess-2"])
    await agents.hear(.asleep, from: .test("a"))
    #expect(agents.cards.isEmpty)
  }

  /// The person has seen it: that it goes on is no news.
  @Test
  func aGuessThatWasSeenStaysAway() async {
    await agents.hear(.mayAsk(.site("example.com")))
    await agents.store.send(.notch(.ended(card: "a/guess-1")))
    await agents.hear(.mayAsk(.site("example.com")))
    #expect(agents.cards.isEmpty)
  }

  /// It is a guess, and the other is sure: the chat's row leads to that.
  @Test
  func besideAPermissionItIsASecondCard() async {
    await agents.hear(.waits(.test(1)))
    await agents.hear(.mayAsk(.site("example.com")))
    #expect(agents.cards.map(\.id) == ["a/guess-2", "a/wait-1"])
    await agents.store.send(.chatsTapped)
    #expect(agents.cards.last?.rows.map(\.opens) == ["a/wait-1"])
  }

  // MARK: - Where nobody says that it is over

  /// It never says that "Yes" was pressed in it. So its card always names it, also when he wrote to another chat there
  /// last, and ends as the terminal comes forward. With the mod the chat itself says when the wait is over.
  @Test
  func anOldTerminalsWaitEndsAsItsTerminalComesForward() async {
    let old = Chat.test("a", home: .app(.iTerm), hasMod: false)
    let new = Chat.test("b", home: .app(.iTerm))
    await agents.hear(.wrote, from: .test("c", home: .app(.iTerm)))
    await agents.hear(.waits(.tool("github")), from: old)
    await agents.hear(.waits(.tool("github")), from: new)
    #expect(agents.cards.map(\.life) == [.untilSeen, .untilAnswered])
    #expect(agents.cards.map(\.app) == [AppInfo.iTerm.bundleID, nil])
    // The shell ends what was only to be seen; what work waits for stays, also once he has gone there.
    await agents.store.send(.notch(.ended(card: "a/wait-1")))
    agents.running.setValue([.iTerm])
    await agents.press("open", on: "b/wait-1")
    await agents.store.finish()
    #expect(agents.cards.map(\.id) == ["b/wait-1"] && agents.opened.value == [AppInfo.iTerm.bundleID])
  }

  /// While it is in front he sees the prompt itself, and "Yes" there tells nobody: nothing may come of it later.
  @Test
  func inFrontOfItAnOldTerminalsWaitIsOverAtOnce() async {
    let old = Chat.test("a", home: .app(.iTerm), hasMod: false)
    agents.frontApp.setValue("com.apple.Safari")
    await agents.hear(.waits(.tool("github")), from: old)
    await agents.settle()
    #expect(agents.cards.map(\.id) == ["a/wait-1"])
    await agents.hear(.goesOn, from: old)
    agents.frontApp.setValue(AppInfo.iTerm.bundleID)
    await agents.hear(.waits(.tool("github")), from: old)
    // The mod says when it is over, and until then it stands.
    await agents.hear(.waits(.tool("github")), from: .test("b", home: .app(.iTerm)))
    await agents.settle()
    #expect(agents.cards.map(\.id) == ["b/wait-1"])
    // In the list it still waits: whether he has answered nobody knows.
    #expect(agents.store.state.chats[id: "a"]?.wait != nil)
  }

  /// Vortex starts while Claude waits already: only the list of open chats tells of that, and nobody when it is over. So
  /// it ends as the chat's app comes forward, as an old terminal's does.
  @Test
  func whatWaitedBeforeVortexCameWaitsToo() async {
    func open(_ id: String, home: Chat.Home = .claudeApp, _ status: OpenChat.Status = .waiting, isHeard: Bool = true) -> OpenChat {
      OpenChat(chat: .test(id, home: home, hasMod: false), status: status, isHeard: isHeard)
    }
    agents.frontApp.setValue("com.apple.Safari")
    let chats = [
      open("a"), open("b", .working), open("c", .idle), open("before the plugin", isHeard: false),
      open("app unknown", home: .app(nil)), open("d", home: .app(.iTerm)),
    ]
    await agents.store.send(.openChatsFound(chats))
    await agents.settle()
    #expect(agents.cards.map(\.id) == ["a/wait-1", "d/wait-1"])
    #expect(agents.cards.map(\.life) == [.untilSeen, .untilSeen])
    #expect(agents.cards.map(\.app) == [ClaudeFinder.appID, AppInfo.iTerm.bundleID])
    // Once it is over the next look doesn't bring it back.
    await agents.store.send(.notch(.ended(card: "a/wait-1")))
    await agents.store.send(.openChatsFound(chats))
    await agents.settle()
    #expect(agents.cards.map(\.id) == ["d/wait-1"])
  }

  /// It has asked since `claude` was asked for the list, which is older.
  @Test
  func anOlderListTakesNoCardAway() async {
    let old = Chat.test("a", home: .app(.iTerm), hasMod: false)
    await agents.hear(.waits(.tool("github")), from: old)
    await agents.store.send(.openChatsFound([OpenChat(chat: old, status: nil, isHeard: true)]))
    await agents.settle()
    #expect(agents.cards.map(\.id) == ["a/wait-1"])
    // A list asked for later knows that "Yes" was pressed.
    await agents.store.send(.openChatsFound([OpenChat(chat: old, status: .working, isHeard: true)]))
    #expect(agents.cards.isEmpty)
  }

  /// He has started Vortex with the prompt before his eyes.
  @Test
  func whatWaitedInFrontOfHimIsOverAtOnce() async {
    agents.frontApp.setValue(ClaudeFinder.appID)
    await agents.store.send(.openChatsFound([OpenChat(chat: .test("a", hasMod: false), status: .waiting, isHeard: true)]))
    await agents.settle()
    #expect(agents.cards.isEmpty)
  }

  @Test
  func aWaitBesideAQuestionIsASecondCard() async {
    await agents.hear(.asks(agents: 1))
    await agents.hear(.began)
    await agents.hear(.waits(.tool("github")))
    #expect(agents.cards.map(\.id) == ["a/question-1", "a/wait-2"])
    // A click answers the question only from the question's own card, whatever the other's buttons are called.
    await agents.press("1", on: "a/wait-2")
    await agents.settle()
    #expect(agents.cards.map(\.id) == ["a/question-1", "a/wait-2"] && agents.answers.value.isEmpty)
    await agents.press("1", on: "a/question-1")
    await agents.reply(true)
    #expect(agents.cards.map(\.id) == ["a/wait-2"] && agents.answers.value == ["a 1 1"])
    await agents.hear(.goesOn)
    #expect(agents.cards.isEmpty)
  }
}
