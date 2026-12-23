import ComposableArchitecture
import Foundation
import Testing
import VortexCore

@testable import FeatureAgents

/// Vortex's plugin in Claude Code: one click brings it, removing the feature takes it away, and nothing else touches it.
@MainActor
struct ConnectionTests {
  let agents = AgentsHarness()
  var store: TestStoreOf<AgentsFeature> { agents.store }
  var connection: AgentsFeature.Connection { store.state.connection }
  var isStepDone: Bool { store.state.stepsDone.contains(AgentsFeature.id) }

  @Test
  func oneClickConnects() async {
    #expect(!store.state.settings.isConnected && !isStepDone)
    await store.send(.connection(.connectTapped))
    #expect(connection.running == .connect && !store.state.settings.isConnected)
    await agents.connects(.connected)
    #expect(store.state.settings.isConnected && isStepDone && connection.running == nil && connection.failure == nil)
    #expect(agents.commands.value == ["connect"])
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

    // Added again, by Undo or a year later, it brings the plugin back, once it listens.
    await store.send(.started)
    await store.receive(\.connection.begun)
    #expect(agents.commands.value == ["disconnect", "refresh", "listen", "connect"])
    await agents.connects(.connected)
    #expect(store.state.settings.isConnected && isStepDone)
    // From now on it only asks.
    await store.send(.stopped)
    await agents.disconnects(true)
    await store.send(.started)
    await store.receive(\.connection.begun)
    await agents.connects(.connected)
    await store.send(.connection(.shown))
    await agents.finds(true)
    #expect(agents.commands.value.suffix(2) == ["connect", "check"])
  }

  /// Undo comes while the plugin is just being taken away: one command after the other, and the last wish counts.
  @Test
  func removedAndUndoneItEndsConnected() async {
    agents.set { $0.isConnected = true }
    await store.send(.stopped)
    await store.send(.started)
    await store.receive(\.connection.begun)
    #expect(connection.running == .disconnect)
    await agents.disconnects(true)
    #expect(connection.running == .connect)
    await agents.connects(.connected)
    #expect(store.state.settings.isConnected && isStepDone && connection.running == nil)

    // The other way round: removed while it connects.
    await store.send(.stopped)
    await store.send(.started)
    await store.receive(\.connection.begun)
    await store.send(.stopped)
    await agents.disconnects(true)
    #expect(!store.state.settings.isConnected && connection.running == nil)
    #expect(agents.commands.value.filter { ["connect", "disconnect"].contains($0) } == ["disconnect", "connect", "disconnect"])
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
    await agents.connects(.connected)
    agents.set { $0.isConnected = false }
    await store.send(.connection(.begun))
    await store.send(.stopped)
    await agents.finds(true)
    #expect(connection.running == .disconnect)
    await agents.disconnects(true)
    await store.send(.connection(.connectTapped))
    await store.send(.stopped)
    await agents.connects(.notInstalled)
    #expect(connection.running == nil && store.state.leftovers.isEmpty)
  }

  /// Never connected, it has nothing to take along.
  @Test
  func neverConnectedItRunsNothing() async {
    await store.send(.stopped)
    await store.finish()
    #expect(agents.commands.value.isEmpty && !store.state.settings.isTakenAway)
  }

  @Test
  func takenAwayInClaudeCodeItOffersConnectAndDoesNothing() async {
    agents.set { $0.isConnected = true }
    await store.send(.stopped)
    await agents.disconnects(true)
    await store.send(.started)
    await store.receive(\.connection.begun)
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

  /// A card of two buttons that comes at once; whatever he does with it only puts it away.
  @Test(arguments: [NotchCardAnswer.pressed(card: "example", button: "0"), .pressed(card: "example", button: "1"), .ended(card: "example")])
  func theExampleAnswersNobody(answer: NotchCardAnswer) async {
    await store.send(.connection(.exampleTapped))
    let card = agents.cards.first
    #expect(agents.cards.count == 1 && card?.id == "example" && card?.isCalledFor == true)
    #expect(card?.buttons.map(\.kind) == [.main, .other])
    await store.send(.notch(answer))
    await store.finish()
    #expect(agents.cards.isEmpty && agents.answers.value.isEmpty && agents.opened.value.isEmpty)
  }
}
