import ComposableArchitecture
import Foundation
import Testing
import VortexCore
import VortexPlatform

@testable import FeatureAgents

/// Claude's chats, on the card the person calls for.
@MainActor
struct ChatsCardTests {
  let agents = AgentsHarness()

  private var card: NotchCard? { agents.cards.first { $0.id == "chats" } }
  private var rows: [NotchCard.Row] { card?.rows ?? [] }

  private func row(_ chat: String) -> NotchCard.Row? { rows.first { $0.id == chat } }

  /// The key, or the button in Home's dock; then `claude` lists the open chats.
  private func call(_ open: [OpenChat]? = nil) async {
    agents.openChats.setValue(open)
    await agents.store.send(.chatsTapped)
    await agents.store.receive(\.openChatsFound)
  }

  /// Then who works, then who is done, each from the latest event on.
  @Test
  func whoWaitsStandsFirst() async {
    await agents.works(.seconds(60), chat: .test("done"))
    await agents.works(.seconds(60), chat: .test("done later"))
    await agents.hear(.began, from: .test("works"))
    await agents.clock.advance(by: .seconds(60))
    await agents.hear(.waits(.command("rm it", reason: nil)), from: .test("waits"))
    await agents.clock.advance(by: .seconds(60))
    await agents.works(.seconds(60), chat: .test("asks"), ends: .asks())
    await agents.clock.advance(by: .seconds(1))
    await agents.hear(.failed(.signIn), from: .test("failed"))
    await agents.passes("failed/failed-1")
    await agents.clock.advance(by: .seconds(120))
    await call()
    #expect(card?.isCalledFor == true && card?.text == nil)
    #expect(rows.map(\.id) == ["failed", "asks", "waits", "works", "done later", "done"])
    #expect(rows.allSatisfy { $0.title == "Fix the login tests" && $0.text == "vortex" })
    let notes = rows.map { $0.note ?? "" }
    #expect(notes[1].contains("2") && notes[2].contains("4") && notes[3].contains("5"))
    // The others have the time of the day.
    #expect(Set(notes).count == 6 && notes.allSatisfy { $0.contains(where: \.isNumber) })
    // While it is out it follows them.
    await agents.hear(.began, from: .test("asks"))
    await agents.hear(.wrote, from: .test("asks"))
    #expect(rows.map(\.id) == ["failed", "waits", "asks", "works", "done later", "done"])
  }

  /// How long a question waits is counted from the turn that asked it, whatever has woken the chat since; and the Mac's
  /// sleep is no time to wait or to work in.
  @Test
  func theirAgesAreTheirOwn() async {
    await agents.hear(.asks(), from: .test("asks"))
    await agents.hear(.waits(.other), from: .test("waits"))
    await agents.hear(.began, from: .test("works"))
    await agents.clock.advance(by: .seconds(3 * 3600))
    await agents.hear(.began, from: .test("asks"))
    await agents.hear(.says("The build is ready."), from: .test("asks"))
    agents.sleeps(.seconds(9 * 3600))
    await call()
    for chat in ["asks", "waits", "works"] {
      let note = row(chat)?.note ?? ""
      #expect(note.contains("3") && note.filter(\.isNumber).count == 1, "\(chat): \(note)")
    }
  }

  /// "works", not "works 0 sec".
  @Test
  func underAMinuteTheWordIsAlone() async {
    await agents.hear(.waits(.other), from: .test("waits"))
    await agents.hear(.began, from: .test("works"))
    func numbers() -> [String] { rows.map { ($0.note ?? "-").filter { $0.isNumber || $0 == "-" } } }
    await agents.clock.advance(by: .seconds(59))
    await call()
    #expect(numbers() == ["", ""])
    await agents.clock.advance(by: .seconds(1))
    await agents.store.send(.timePassed)
    #expect(numbers() == ["1", "1"])
  }

  /// A click on it brings the card out; what has no card any more leads to the chat.
  @Test
  func aWaitingRowNamesItsCard() async {
    await agents.hear(.asks(), from: .test("a"))
    await agents.hear(.waits(.plan("1. Do it")), from: .test("b"))
    await agents.hear(.failed(.signIn), from: .test("c"))
    await agents.hear(.says(), from: .test("d"))
    await call()
    // The error is still only a line.
    #expect(["a", "b", "c", "d"].map { row($0)?.opens } == ["a/question-1", "b/wait-1", nil, nil])
    await agents.passes("c/failed-1")
    #expect(row("c")?.opens == "c/failed-1")
    // Of two cards the latest.
    await agents.hear(.waits(.other), from: .test("a"))
    #expect(row("a")?.opens == "a/wait-2")
    // Its card has gone, and it still waits.
    await agents.store.send(.notch(.ended(card: "a/wait-2")))
    await agents.store.send(.notch(.ended(card: "a/question-1")))
    #expect(row("a")?.opens == nil && rows.last?.id == "d")
    // A question seen and left alone holds nothing up, but for one that says so.
    await agents.hear(.goesOn, from: .test("a"))
    #expect(rows.suffix(2).map(\.id).sorted() == ["a", "d"])
    await agents.hear(.asks("Which one?", isBlocking: true), from: .test("d"))
    await agents.store.send(.notch(.ended(card: "d/question-1")))
    #expect(rows.last?.id == "a" && row("d")?.opens == nil)
    // Asleep nobody there would hear the answer: the chat is at rest, and is forgotten in time.
    let waits = row("d")?.note
    await agents.hear(.asleep, from: .test("d"))
    #expect(row("d")?.note != waits)
    await agents.clock.advance(by: .seconds(12 * 3600))
    await agents.hear(.asleep, from: .test("d"))
    #expect(row("d") == nil)
  }

  /// Nobody knows in which app it is: only its card can be brought out.
  @Test
  func aRowThatLeadsNowhereIsNoButton() async {
    let unknown = Chat.test("a", home: .app(nil))
    await agents.hear(.asks(), from: unknown)
    await call([
      OpenChat(chat: unknown, status: .idle, isHeard: true), OpenChat(chat: .test("b"), status: .idle, isHeard: false),
      OpenChat(chat: .test("c", home: .app(.iTerm)), status: .idle, isHeard: false),
      OpenChat(chat: .test("d", home: .app(nil)), status: .idle, isHeard: false),
    ])
    #expect(["a", "b", "c", "d"].map { row($0)?.isButton } == [true, true, true, false])
    await agents.hear(.wrote, from: unknown)
    #expect(row("a")?.isButton == false)
  }

  @Test
  func anotherRowOpensItsChat() async {
    agents.running.setValue([.iTerm])
    let unheard = OpenChat(chat: .test("b", home: .app(.iTerm)), status: .idle, isHeard: false)
    await agents.hear(.says(), from: .test("a"))
    await call([unheard])
    await agents.press("a", on: "chats")
    #expect(agents.cards.isEmpty)
    await call([unheard])
    await agents.press("b", on: "chats")
    await agents.store.finish()
    #expect(agents.cards.isEmpty)
    #expect(agents.opened.value == ["\(ClaudeFinder.appID) claude://resume?session=a", AppInfo.iTerm.bundleID])
  }

  @Test
  func theSameKeyTakesItAway() async {
    await call()
    #expect(card != nil)
    await agents.store.send(.chatsTapped)
    #expect(agents.cards.isEmpty)
    await call()
    await agents.store.send(.notch(.ended(card: "chats")))
    #expect(agents.cards.isEmpty)
    // One card is called for at a time.
    await agents.store.send(.connection(.exampleTapped))
    await call()
    #expect(agents.cards.map(\.id) == ["chats"])
  }

  /// An old terminal doesn't tell that Esc has stopped a turn, or that "Yes" was pressed. What a chat with the mod says
  /// itself holds.
  @Test
  func anIdleChatIsPutRight() async {
    let (stopped, goesOn) = (Chat.test("stopped", hasMod: false), Chat.test("goes on", hasMod: false))
    for chat in [stopped, goesOn, .test("new")] {
      await agents.hear(.began, from: chat)
      await agents.hear(.waits(.other), from: chat)
    }
    await call([
      OpenChat(chat: stopped, status: .idle, isHeard: true), OpenChat(chat: goesOn, status: .working, isHeard: true),
      OpenChat(chat: .test("new"), status: .idle, isHeard: true),
    ])
    #expect(agents.cards.map(\.id) == ["new/wait-1", "chats"] && rows.map(\.id) == ["new", "goes on", "stopped"])
    #expect(row("goes on")?.note != nil && row("stopped")?.note == nil)
    // Its next turn is work of its own.
    await agents.clock.advance(by: .seconds(600))
    await agents.works(.seconds(300), chat: stopped)
    #expect(agents.store.state.chats[id: "stopped"]?.finished?.duration == .seconds(300))
  }

  /// Its last event, that is: neither its name nor its sleep is one. Who waits or works stays.
  @Test
  func twelveHoursThenItIsForgotten() async {
    await agents.hear(.says(), from: .test("done"))
    await agents.hear(.began, from: .test("works"))
    await agents.hear(.waits(.other), from: .test("waits"))
    // By the clock on the wall, as "done at 14:05" is read: the Mac may sleep meanwhile.
    agents.sleeps(.seconds(9 * 3600))
    await agents.clock.advance(by: .seconds(3 * 3600 - 1))
    await agents.hear(.named, from: .test("done"))
    await agents.hear(.asleep, from: .test("done"))
    await call([OpenChat(chat: .test("done"), status: .idle, isHeard: true)])
    #expect(rows.map(\.id) == ["waits", "works", "done"])
    await agents.clock.advance(by: .seconds(1))
    await agents.hear(.named, from: .test("done"))
    #expect(rows.map(\.id) == ["waits", "works"])
  }

  @Test
  func nineChatsAreSixAndThreeMore() async {
    for chat in 1...9 {
      await agents.hear(.says(), from: .test("\(chat)"))
      await agents.clock.advance(by: .seconds(1))
    }
    await call()
    #expect(rows.map(\.id) == ["9", "8", "7", "6", "5", "4"] && card?.text?.contains("3") == true)
    for chat in 1...3 { await agents.hear(.closed, from: .test("\(chat)")) }
    #expect(rows.count == 6 && card?.text == nil)
  }

  @Test
  func withoutChatsItSaysSo() async {
    // `claude` doesn't answer: nobody knows whether there are any.
    await call(nil)
    let title = card?.title
    #expect(title != nil && rows.isEmpty)
    await agents.store.send(.chatsTapped)
    await call([])
    #expect(card?.title != title && rows.isEmpty && card?.text == nil)
    // One that has only been opened: there is nothing to say of it yet.
    await agents.hear(.opened)
    #expect(card?.title == title && rows.map(\.id) == ["a"] && row("a")?.note == nil)
  }

  /// Of a chat that doesn't talk to Vortex `claude` says what it does, not since when.
  @Test
  func theUnheardStandThereToo() async {
    await agents.hear(.began, from: .test("a"))
    await call([
      OpenChat(chat: .test("idle"), status: .idle, isHeard: false),
      OpenChat(chat: .test("works", name: nil), status: .working, isHeard: false),
      OpenChat(chat: .test("waits"), status: .waiting, isHeard: false),
      OpenChat(chat: .test("a"), status: .working, isHeard: true),
    ])
    #expect(rows.map(\.id) == ["waits", "a", "works", "idle"])
    #expect(row("works")?.title == "vortex" && row("works")?.text == nil)
    #expect(row("idle")?.note == nil)
    #expect(["waits", "works"].allSatisfy { row($0)?.note?.contains(where: \.isNumber) == false })
    await agents.hear(.closed, from: .test("waits"))
    #expect(rows.map(\.id) == ["a", "works", "idle"])
    // `claude` doesn't answer.
    await agents.store.send(.openChatsFound(nil))
    #expect(rows.map(\.id) == ["a"])
  }

  /// The card is out for minutes, and nothing happens in any chat.
  @Test
  func theirAgesGoOnWhileTheCardIsOut() async {
    await agents.hear(.waits(.other), from: .test("waits"))
    await agents.clock.advance(by: .seconds(180))
    await call()
    #expect(row("waits")?.note?.contains("3") == true)
    await agents.pass(.seconds(300))
    #expect(row("waits")?.note?.contains("8") == true)
    // Put away, it wakes nobody any more.
    await agents.store.send(.chatsTapped)
    #expect(agents.store.state.nextChange(after: agents.store.dependencies.date.now) == nil)
  }

  @Test
  func theLineOfSeveralLeadsToThem() async {
    for chat in ["a", "b"] { await agents.works(.seconds(300), chat: .test(chat)) }
    await agents.store.send(.notch(.lineOpened("done")))
    await agents.store.receive(\.openChatsFound)
    await agents.store.send(.notch(.lineEnded("done")))
    #expect(rows.map(\.id) == ["b", "a"] && agents.lines.isEmpty && agents.opened.value.isEmpty)
  }
}
