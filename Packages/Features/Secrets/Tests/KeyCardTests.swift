import ComposableArchitecture
import Foundation
import Testing
import VortexCore
import VortexPlatform

@testable import FeatureSecrets

/// A request at the notch: what its card says, and that no way leads past it.
extension SecretsFeatureTests {
  /// What Keys ask at the notch now.
  func cards(_ store: TestStoreOf<SecretsFeature>) -> [NotchCard] { store.state.cards[SecretsFeature.id]?.cards ?? [] }

  /// Claude runs `command` in the session, which asks for its keys the first time.
  func ask(_ command: String, folder: String? = nil, id: Int = 1, in store: TestStoreOf<SecretsFeature>) async {
    var arguments: [String: JSONValue] = ["command": .string(command)]
    if let folder { arguments["cwd"] = .string(folder) }
    events.continuation.yield(.call(call(.run, .object(arguments), id: id)))
    await store.receive(\.server.call)
  }

  @Test
  func theCardSaysWhichKeyForHowLongWhereAndWhat() async throws {
    let store = makeStore()
    await start(store)
    await addKey(store)
    await addKey(store, name: "github")
    await ask("psql \"{{prod-db}}\"\n  -c 'select 1'", folder: "/Users/demo/shop", in: store)
    let card = try #require(cards(store).first)
    #expect(card.sender == "Claude Code" && card.place == "shop" && card.topic == nil)
    #expect(card.title.contains("prod-db") && card.text?.isEmpty == false)
    #expect(card.box?.lines.map(\.text) == ["/Users/demo/shop", "psql \"{{prod-db}}\"", "  -c 'select 1'"])
    #expect(card.box?.lines.map(\.kind) == [.place, .plain, .plain])
    #expect(card.buttons.map(\.kind) == [.other, .main] && card.life == .untilAnswered && card.app == nil)
    // Without a folder it runs in the home folder, and the card says so too.
    await ask("gh api -H \"{{github}}\" && psql \"{{prod-db}}\"", id: 2, in: store)
    #expect(cards(store).count == 2 && cards(store)[1].title.contains("github, prod-db"))
    #expect(cards(store)[1].box?.lines.first == .init(text: URL.homeDirectory.path, kind: .place))
    await store.send(.stop)
  }

  /// An empty folder is none: a path that says nothing would be Vortex's own.
  @Test
  func anEmptyFolderIsTheHomeFolder() async throws {
    let store = makeStore()
    await start(store)
    await addKey(store)
    await ask("psql \"{{prod-db}}\"", folder: "", in: store)
    let card = try #require(cards(store).first)
    #expect(card.place == nil && card.box?.lines.first == .init(text: URL.homeDirectory.path, kind: .place))
    answers.continuation.yield(.pressed(card: card.id, button: "allow"))
    await store.receive(\.commandEnded)
    #expect(ran.value.count == 1 && ran.value.first?.folder == nil)
    await store.send(.stop)
  }

  /// A press answers the request on its card, whatever came since; a button nobody knows allows nothing.
  @Test
  func aPressAnswersTheRequestOnItsCard() async throws {
    let store = makeStore()
    await start(store)
    await addKey(store)
    await addKey(store, name: "github")
    await ask("psql \"{{prod-db}}\"", id: 1, in: store)
    await ask("gh api -X DELETE repos/x/y -H \"{{github}}\"", id: 2, in: store)
    let shown = cards(store).map(\.id)
    answers.continuation.yield(.pressed(card: "a card of a run before", button: "allow"))
    answers.continuation.yield(.pressed(card: shown[0], button: "allow"))
    await store.receive(\.approveTapped)
    await store.receive(\.commandEnded)
    #expect(ran.value.map(\.command) == [#"psql "${VORTEX_KEY_1}""#] && cards(store).map(\.id) == [shown[1]])
    answers.continuation.yield(.pressed(card: shown[1], button: "deny"))
    await store.receive(\.denyTapped)
    #expect(cards(store).isEmpty)
    // The session is the first key's alone.
    await ask("gh api -H \"{{github}}\"", id: 3, in: store)
    answers.continuation.yield(.pressed(card: cards(store)[0].id, button: "?"))
    await store.receive(\.denyTapped)
    #expect(ran.value.count == 1)
    await store.send(.stop)
  }

  /// Claude calls tools side by side: what waits for the same key in the session runs too, as a later call would. Another
  /// session's request waits on, and so does one that needs a key nobody has allowed.
  @Test
  func oneAllowAnswersWhatElseWaitsForItsKey() async throws {
    let store = makeStore()
    await start(store)
    await addKey(store)
    await addKey(store, name: "github")
    await ask("one {{prod-db}}", id: 1, in: store)
    await ask("two {{PROD-DB}}", id: 2, in: store)
    await ask("three {{prod-db}} {{github}}", id: 3, in: store)
    events.continuation.yield(.sessionStarted(MCPSession(id: "s2", client: session.client)))
    let elsewhere = MCPCall(id: UUID(4), session: "s2", client: session.client, tool: .run, arguments: ["command": "four {{prod-db}}"])
    events.continuation.yield(.call(elsewhere))
    await store.receive(\.server.call)
    let shown = cards(store).map(\.id)
    answers.continuation.yield(.pressed(card: shown[0], button: "allow"))
    await store.receive(\.approveTapped)
    #expect(cards(store).map(\.id) == Array(shown.dropFirst(2)))
    try await eventually { [ran] in Set(ran.value.map(\.command)) == ["one ${VORTEX_KEY_1}", "two ${VORTEX_KEY_1}"] }
    // The third asked for both keys: its own Allow, and only it, brings the other.
    answers.continuation.yield(.pressed(card: shown[2], button: "allow"))
    await store.receive(\.approveTapped)
    #expect(cards(store).map(\.id) == [shown[3]])
    try await eventually { [ran] in ran.value.count == 3 }
    await store.send(.stop)
  }

  /// Hidden for good it isn't denied: nobody said no, and it still waits in the tab until its time is up.
  @Test
  func hiddenForGoodItRunsOut() async throws {
    let store = makeStore()
    await start(store)
    await addKey(store)
    await ask("psql \"{{prod-db}}\"", in: store)
    answers.continuation.yield(.ended(card: cards(store)[0].id))
    await store.receive(\.cardAnswered)
    await clock.advance(by: SecretsFeature.answerTime - .seconds(1))
    #expect(store.state.approvals.count == 1 && replies.value.isEmpty)
    await clock.advance(by: .seconds(1))
    await store.receive(\.approvalUnanswered)
    #expect(cards(store).isEmpty)
    try await eventually { [replies] in replies.value.first?.text.contains("Nobody allowed {{prod-db}} in time") == true }
    #expect(ran.value.isEmpty)
    await store.send(.stop)
  }

  /// Claude gives it up, its session ends, the port changes, Keys go off: the card goes with the request.
  @Test
  func everyEndTakesTheCardBack() async throws {
    let store = makeStore()
    await start(store)
    await addKey(store)
    func asked(_ id: Int) async { await ask("psql \"{{prod-db}}\"", id: id, in: store); #expect(cards(store).count == 1) }
    await asked(1)
    events.continuation.yield(.cancelled(UUID(1)))
    await store.receive(\.server.cancelled)
    #expect(cards(store).isEmpty)
    await asked(2)
    events.continuation.yield(.sessionEnded(session.id))
    await store.receive(\.server.sessionEnded)
    #expect(cards(store).isEmpty)
    events.continuation.yield(.sessionStarted(session))
    await store.receive(\.server.sessionStarted)
    await asked(3)
    await store.send(.portChanged(50_000))
    #expect(cards(store).isEmpty)
    await store.send(.stop)
    #expect(store.state.cards[SecretsFeature.id] == nil)
  }

  /// What a click can't be shown whole isn't asked at all: Claude hears why, and nothing runs. The folder's line counts.
  @Test
  func whatCantBeShownWholeIsntAsked() async throws {
    let store = makeStore()
    await start(store)
    await addKey(store)
    func lines(_ count: Int) -> String { "{{prod-db}}" + String(repeating: "\nx", count: count - 1) }
    await ask(lines(199), folder: "/a", id: 1, in: store)
    #expect(cards(store).count == 1 && replies.value.isEmpty)
    let refused = [lines(200), "{{prod-db}}" + String(repeating: "x", count: 20_000), "{{prod-db}} א"]
    for (index, command) in refused.enumerated() {
      await ask(command, folder: "/a", id: index + 2, in: store)
      try await eventually { [replies] in replies.value.count == index + 1 }
    }
    #expect(replies.value.allSatisfy { $0.isError && $0.text.contains("can't be shown this command whole") })
    #expect(cards(store).count == 1 && ran.value.isEmpty)
    await store.send(.stop)
  }

  /// In the folder, in the command, on the card and in the tab alike.
  @Test
  func whatDrawsNothingIsWrittenOut() async throws {
    let store = makeStore()
    await start(store)
    await addKey(store)
    await ask("{{prod-db}} v1\u{200B} --yes\u{202E}", folder: "/a\u{200B}b", in: store)
    #expect(cards(store)[0].box?.lines.map(\.text) == ["/a⟨U+200B⟩b", "{{prod-db}} v1⟨U+200B⟩ --yes⟨U+202E⟩"])
    #expect(cards(store)[0].place == "a⟨U+200B⟩b")
    #expect(store.state.approvals[0].lines == cards(store)[0].box?.lines)
    await store.send(.stop)
  }
}
