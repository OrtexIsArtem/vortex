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
      .form(server: "github", message: nil, isSignIn: true), .other,
    ]
    for (index, prompt) in prompts.enumerated() {
      await agents.hear(.waits(prompt), from: .test("\(index)"))
    }
    let cards = agents.cards
    #expect(cards.count == prompts.count && Set(cards.map(\.title)).count == prompts.count)
    #expect(cards.allSatisfy { $0.buttons.map(\.id) == ["open"] && $0.buttons.first?.kind == .open })
    // Claude's own question is the title, and so are the names of what it wants to use.
    #expect(cards[1].title.contains("Login.swift") && !cards[1].title.contains("/"))
    #expect(cards[3].title.contains("github"))
    #expect(cards[5].title == "Which color?" && cards[6].title == "Which size?")
    // Under it what one should know before going there: several questions say so.
    #expect(cards.map(\.text).enumerated().filter { $0.element == nil }.map(\.offset) == [1, 3, 5, 8, 9])
    #expect(cards[0].text == "swift test" && cards[2].text == "https://x.y" && cards[7].text == "Which account?")
    #expect(cards[4].text == "Read")
  }

  /// The plan's first words, not its heading: the title says already that it is one. Where there is nothing else, it is
  /// better than nothing.
  @Test(arguments: [
    ("# Fix the login\n\n## Context\n\nThe tests need a **clock**.\n1. Give them one\n2. Run them\n3. Push", "The tests need a clock.\nGive them one\nRun them"),
    ("\n  \n1. Read\n \n# Then\n2. Write", "Read\nThen\nWrite"),
    ("# Fix the login\n---\nRead", "Read"),
    ("#hash is no heading\nRead", "#hash is no heading\nRead"),
    ("\n## Fix the *login*\n\n", "Fix the login"),
  ])
  func aPlanSaysWhatIsInIt(plan: String, text: String) async {
    await agents.hear(.waits(.plan(plan)))
    #expect(agents.cards.map(\.text) == [text])
  }

  /// Why Claude wants to run it says more than the command.
  @Test
  func theReasonComesBeforeTheCommand() async {
    await agents.hear(.waits(.command("swift test --filter Login", reason: "Run the login tests")))
    #expect(agents.cards.map(\.text) == ["Run the login tests"])
  }

  @Test(arguments: [
    ChatEvent.Kind.goesOn, .wrote, .stopped, .says(), .asks(), .failed(.overloaded), .asleep, .closed,
  ])
  func itGoesAsTheChatGoesOn(event: ChatEvent.Kind) async {
    await agents.hear(.waits(.tool("github")))
    #expect(agents.cards.map(\.id) == ["a/wait-1"])
    await agents.hear(event)
    #expect(!agents.cards.contains { $0.id == "a/wait-1" })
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

  /// An agent in the background waits on as the turn ends, and the chat tells of it again: he sees one card, not two.
  @Test
  func anAgentsWaitOutlivesTheTurn() async {
    await agents.hear(.waits(.tool("github")))
    await agents.hear(.says("One agent works on it.", agents: 1))
    await agents.hear(.waits(.tool("github")))
    #expect(agents.cards.map(\.id) == ["a/wait-1"])
    await agents.hear(.goesOn)
    #expect(agents.cards.isEmpty)
  }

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
    #expect(agents.cards.map(\.app) == [Chat.claudeAppID, AppInfo.iTerm.bundleID])
    // Once it is over the next look doesn't bring it back.
    await agents.store.send(.notch(.ended(card: "a/wait-1")))
    await agents.store.send(.openChatsFound(chats))
    await agents.settle()
    #expect(agents.cards.map(\.id) == ["d/wait-1"])
  }

  /// He has started Vortex with the prompt before his eyes.
  @Test
  func whatWaitedInFrontOfHimIsOverAtOnce() async {
    agents.frontApp.setValue(Chat.claudeAppID)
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
