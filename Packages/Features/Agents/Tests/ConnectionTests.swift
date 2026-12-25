import ComposableArchitecture
import Foundation
import SwiftUI
import Testing
import VortexCore

@testable import FeatureAgents

/// Vortex's plugin in Claude Code: adding the feature or one click brings it, removing the feature takes it away, and
/// nothing else touches it.
@MainActor
struct ConnectionTests {
  let agents = AgentsHarness()
  var store: TestStoreOf<AgentsFeature> { agents.store }
  var connection: AgentsFeature.Connection { store.state.connection }
  var isStepDone: Bool { store.state.stepsDone.contains(AgentsFeature.id) }

  @Test
  func oneClickConnects() async {
    #expect(!store.state.isConnected && !isStepDone && !connection.isConnecting)
    // The step has only just come and still looks for the plugin itself: the click shows at once all the same.
    await store.send(.connection(.shown))
    await store.send(.connection(.connectTapped))
    #expect(connection.isConnecting)
    await agents.finds(false)
    #expect(connection.isConnecting && !store.state.isConnected)
    await agents.connects(.connected)
    #expect(store.state.isConnected && isStepDone && !connection.isConnecting && connection.failure == nil)
    #expect(agents.commands.value == ["check", "connect"])
  }

  /// Each says what to do; only one who hasn't got Claude Code is sent to where it is.
  @Test
  func eachFailureHasItsLine() async {
    let failures: [ClaudeConnection.Outcome] = [.notInstalled, .tooOld, .forbidden, .failed]
    for failure in failures {
      await store.send(.connection(.connectTapped))
      #expect(connection.failure == nil)
      await agents.connects(failure)
      #expect(connection.failure == failure && !store.state.settings.isConnected && !isStepDone)
    }
    #expect(Set(failures.compactMap(\.line)).count == 4 && ClaudeConnection.Outcome.connected.line == nil)
    await store.send(.connection(.downloadTapped))
    await store.finish()
    #expect(agents.opened.value == ["https://claude.com/claude-code"])
    // Added anew the feature begins anew.
    await store.send(.stopped)
    await agents.disconnects(true)
    await store.send(.started)
    #expect(connection.failure == nil)
  }

  /// "Hears 0 of 2" would say nothing that the sentence without numbers doesn't.
  @Test
  func howManyChatsAreHeardIsSaidOnceOneIs() {
    func chats(_ heard: Bool...) -> [OpenChat] { heard.map { OpenChat(chat: .test("a"), status: .idle, isHeard: $0) } }
    let unknown = ConnectView.openChats(nil), some = ConnectView.openChats(chats(true, false))
    #expect(unknown != nil && some != nil && some != unknown)
    #expect(ConnectView.openChats(chats(false, false)) == unknown)
    #expect(ConnectView.openChats(chats(true, true)) == nil && ConnectView.openChats([]) == nil)
  }

  /// Added, it is connected by itself, and the shell hears once that is over how it ended.
  @Test(arguments: [ClaudeConnection.Outcome.connected, .notInstalled, .tooOld, .forbidden, .failed])
  func theShellHearsHowItEnded(outcome: ClaudeConnection.Outcome) async {
    let store = Store(initialState: AgentsFeature.State(isRunning: true)) {
      AgentsFeature()
    } withDependencies: {
      $0.defaultInMemoryStorage = InMemoryStorage()
      $0.defaultFileStorage = .inMemory
      $0.awakeTime = { .zero }
      $0.date = .constant(AgentsHarness.start)
      $0.agentsBridge.openChats = { nil }
      $0.claudeConnection.connect = { outcome }
    }
    #expect(await store.connect() == outcome.line)
    #expect(store.state.isConnected == (outcome == .connected))
  }

  // MARK: Coming and going with the feature

  @Test
  func removedItTakesThePluginAlong() async {
    agents.set { $0.isConnected = true }
    await agents.hear(.asks())
    await store.send(.stopped)
    #expect(agents.cards.isEmpty && agents.commands.value == ["disconnect"])
    await agents.disconnects(true)
    #expect(!store.state.settings.isConnected && !isStepDone && store.state.leftovers.isEmpty)

    // Added again, by Undo or a year later, the shell connects it, just before or after it listens: one command after the other.
    for isBefore in [true, false] {
      agents.commands.setValue([])
      // It listens once it has written the plugin's files.
      let (writes, isWritten) = AsyncStream.makeStream(of: Never.self)
      store.dependencies.claudeConnection.refresh = { for await _ in writes {} }
      await store.send(.started)
      if isBefore { await store.send(.connection(.connectTapped)) }
      isWritten.finish()
      await store.receive(\.connection.begun)
      if !isBefore {
        await store.send(.connection(.connectTapped))
        await agents.finds(false)
      }
      await agents.connects(.connected)
      #expect(store.state.settings.isConnected && isStepDone && connection.running == nil)
      #expect(agents.commands.value.filter { $0 == "connect" }.count == 1)
      await store.send(.stopped)
      await agents.disconnects(true)
      #expect(!isStepDone)
    }
  }

  /// Undo comes while the plugin is just being taken away: one command after the other, and the last wish counts.
  @Test
  func removedAndUndoneItEndsConnected() async {
    agents.set { $0.isConnected = true }
    await store.send(.stopped)
    // At once, or the shell would take it for connected already.
    #expect(!isStepDone)
    await store.send(.started)
    await store.receive(\.connection.begun)
    await store.send(.connection(.connectTapped))
    #expect(connection.running == .disconnect)
    await agents.disconnects(true)
    #expect(connection.running == .connect)
    await agents.connects(.connected)
    #expect(store.state.settings.isConnected && isStepDone && connection.running == nil)

    // The other way round: removed again before it has come back.
    await store.send(.stopped)
    await store.send(.started)
    await store.receive(\.connection.begun)
    await store.send(.connection(.connectTapped))
    await store.send(.stopped)
    await agents.disconnects(true)
    #expect(!store.state.settings.isConnected && connection.running == nil)
    #expect(agents.commands.value.filter { $0 == "connect" }.count == 1)
  }

  /// Taken away right after it was added, in one turn of the main thread, it hears nobody: a `run` takes the id by which it
  /// is cancelled only as its task begins.
  @Test(.timeLimit(.minutes(1)))
  func removedAsItIsAddedItHearsNobody() async {
    let heard = LockIsolated(Set<String>())
    @Sendable func listen<Word: Sendable>(_ name: String) -> AsyncStream<Word> {
      _ = heard.withValue { $0.insert(name) }
      let (words, word) = AsyncStream.makeStream(of: Word.self)
      word.onTermination = { _ in _ = heard.withValue { $0.remove(name) } }
      return words
    }
    let store = Store(initialState: AgentsFeature.State()) {
      AgentsFeature()
    } withDependencies: {
      $0.defaultInMemoryStorage = InMemoryStorage()
      $0.defaultFileStorage = .inMemory
      $0.awakeTime = { .zero }
      $0.date = .constant(AgentsHarness.start)
      $0.agentsBridge.events = { listen("the chats") }
      $0.notchCardClient.answers = { _ in listen("the person") }
      $0.claudeConnection.refresh = {}
      $0.claudeConnection.disconnect = { true }
    }
    let started = store.send(.started)
    store.send(.stopped)
    await started.finish()
    // A stream ends a moment after the effect that heard it. One that nobody ends is still there after ten seconds.
    for _ in 0..<500 where !heard.value.isEmpty { try? await Task.sleep(for: .milliseconds(20)) }
    #expect(heard.value.isEmpty && !store.state.isRunning)
  }

  /// Removed while a command runs, that has the last word on whether there is a plugin to take along.
  @Test
  func removedWhileItConnectsItGoes() async {
    await store.send(.connection(.connectTapped))
    await store.send(.stopped)
    await agents.connects(.connected)
    #expect(connection.running == .disconnect)
    await agents.disconnects(true)
    #expect(!store.state.settings.isConnected && !isStepDone)

    // Connected in Claude Code itself, which Vortex is only just finding out.
    await store.send(.connection(.begun))
    await store.send(.stopped)
    await agents.finds(true)
    #expect(connection.running == .disconnect)
    await agents.disconnects(true)
    // Added once more, and removed as `claude` finds that it can't be connected.
    await store.send(.started)
    await store.receive(\.connection.begun)
    await agents.finds(false)
    await store.send(.connection(.connectTapped))
    await store.send(.stopped)
    await agents.connects(.notInstalled)
    await agents.disconnects(true)
    #expect(connection.running == nil && store.state.leftovers.isEmpty)
  }

  /// The shell connects one feature after the other, and this one was removed before its turn: nothing would take its plugin
  /// out again. Asked while the last one is still being taken away, and later.
  @Test
  func removedBeforeItsTurnItStaysOut() async {
    await store.send(.stopped)
    await store.send(.connection(.connectTapped))
    #expect(!connection.isConnecting)
    await agents.disconnects(true)
    await store.send(.connection(.connectTapped))
    #expect(connection.running == nil && agents.commands.value == ["disconnect"])
  }

  /// The plugin may be there also when it was last seen gone, as one that is switched off in Claude Code; where there is
  /// none the bridge does nothing. Who has never connected gets no plugin as he adds the feature again.
  @Test
  func neverConnectedItLooksForItAllTheSame() async {
    await store.send(.stopped)
    #expect(agents.commands.value == ["disconnect"])
    // Undo, while the bridge still looks.
    await store.send(.started)
    await store.receive(\.connection.begun)
    await agents.disconnects(true)
    await agents.finds(false)
    // And a year later.
    await store.send(.stopped)
    await agents.disconnects(true)
    await store.send(.started)
    await store.receive(\.connection.begun)
    await agents.finds(false)
    #expect(!agents.commands.value.contains("connect") && connection.running == nil)
    #expect(!store.state.isConnected && store.state.leftovers.isEmpty)
  }

  /// The bridge can't listen any more: nobody tells what becomes of the chats, so nothing of theirs stays, and
  /// "Connected" would be a lie, whatever `claude` says of the plugin. The next click listens anew.
  @Test
  func whenNobodyListensItIsNotConnected() async {
    let events = AsyncStream.makeStream(of: ChatEvent.self)
    store.dependencies.agentsBridge.events = { events.stream }
    await store.send(.stopped)
    await agents.disconnects(true)
    await store.send(.started)
    await store.receive(\.connection.begun)
    await agents.finds(true)
    events.continuation.yield(ChatEvent(chat: .test(), kind: .waits(.other)))
    await store.receive(\.heard)
    #expect(agents.cards.count == 1 && store.state.isConnected && isStepDone)

    events.continuation.finish()
    await store.receive(\.connection.listeningEnded)
    #expect(agents.cards.isEmpty && !store.state.isConnected && !isStepDone && connection.failure == .failed)
    // `claude` still lists the plugin, and a chat that waits; but nobody would tell when that is over.
    agents.openChats.setValue([OpenChat(chat: .test(), status: .waiting, isHeard: true)])
    await store.send(.connection(.shown))
    await agents.finds(true)
    await store.receive(\.openChatsFound)
    #expect(agents.cards.isEmpty && !store.state.isConnected)
  }

  @Test
  func theNextClickListensAnew() async {
    store.dependencies.agentsBridge.events = { .finished }
    await store.send(.connection(.listeningEnded))
    await store.send(.connection(.connectTapped))
    #expect(connection.failure == nil)
    // In vain: the step still says so once the plugin is there.
    await store.receive(\.connection.listeningEnded)
    await agents.connects(.connected)
    #expect(!store.state.isConnected && connection.failure == .failed)

    // This one comes while `claude` looks for the plugin, and isn't lost.
    store.dependencies.agentsBridge.events = { .never }
    await store.send(.connection(.shown))
    await store.send(.connection(.connectTapped))
    await store.receive(\.connection.begun)
    #expect(connection.isConnecting)
    await agents.finds(false)
    await agents.connects(.connected)
    #expect(store.state.isConnected && isStepDone && connection.failure == nil)
  }

  @Test
  func takenAwayInClaudeCodeItOffersConnectAndDoesNothing() async {
    await store.send(.connection(.connectTapped))
    await agents.connects(.connected)
    agents.commands.setValue([])

    await store.send(.connection(.shown))
    await agents.finds(false)
    #expect(!store.state.settings.isConnected && !isStepDone && connection.running == nil)
    // Nor at the next launch.
    await store.send(.connection(.begun))
    await agents.finds(false)
    #expect(agents.commands.value == ["check", "check"])
    // `claude` doesn't answer: what was seen last holds.
    agents.set { $0.isConnected = true }
    await store.send(.connection(.shown))
    await agents.finds(nil)
    #expect(store.state.settings.isConnected)
  }

  @Test
  func aFailedRemovalLeavesItsCommand() async {
    agents.set { $0.isConnected = true }
    await store.send(.stopped)
    await agents.disconnects(false)
    let leftover = store.state.leftovers[AgentsFeature.id]
    #expect(leftover?.command == ClaudeConnection.removeCommand && leftover?.text.isEmpty == false)
    // It is still there, so the feature added again finds it.
    await store.send(.started)
    #expect(store.state.leftovers.isEmpty)
    await store.receive(\.connection.begun)
    await agents.finds(true)
    #expect(store.state.settings.isConnected)
  }

  // MARK: Once connected

  @Test
  func howManyAreHeard() async {
    agents.openChats.setValue([true, false, false].enumerated().map { index, isHeard in
      OpenChat(chat: .test("\(index)"), status: .idle, isHeard: isHeard)
    })
    await store.send(.connection(.connectTapped))
    await agents.connects(.connected)
    await store.receive(\.openChatsFound)
    #expect(store.state.open?.map(\.isHeard) == [true, false, false])
    // `claude` doesn't answer: how many is unknown again.
    agents.openChats.setValue(nil)
    await store.send(.connection(.shown))
    await agents.finds(true)
    await store.receive(\.openChatsFound)
    #expect(store.state.open == nil)
  }

  /// A card with two answers that comes at once; whatever he does with it only puts it away.
  @Test(arguments: [NotchCardAnswer.pressed(card: "example", button: "0"), .pressed(card: "example", button: "1"),
    .wrote(card: "example", text: "Yes, but only main"), .ended(card: "example")])
  func theExampleAnswersNobody(answer: NotchCardAnswer) async {
    await store.send(.connection(.exampleTapped))
    let card = agents.cards.first
    #expect(agents.cards.count == 1 && card?.id == "example" && card?.isCalledFor == true)
    #expect(card?.buttons.map(\.kind) == [.main, .other, .write])
    await store.send(.notch(answer))
    await store.finish()
    #expect(agents.cards.isEmpty && agents.answers.value.isEmpty && agents.opened.value.isEmpty)
  }
}
