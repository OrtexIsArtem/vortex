// A build without Keys, as any feature can be removed, leaves this out.
#if canImport(FeatureSecrets)
  import ComposableArchitecture
  import Foundation
  import Testing
  import VortexCore

  @testable import FeatureSecrets
  @testable import VortexShell

  /// A key's card under the shell's own rules, for what matters most with a key: nobody allows it by accident, and nobody
  /// misses it.
  @MainActor
  struct KeysAtTheNotchTests {
    let notch = CardsHarness()
    let card = Approval(
      id: UUID(1),
      call: MCPCall(id: UUID(1), session: "s1", client: "Claude Code", tool: .run, arguments: ["cwd": "/Users/demo/shop"]),
      names: ["prod-db"], command: "psql \"{{prod-db}}\""
    ).card

    /// Claude Code asks whether to run a command, and then Keys whether it may have the key. The second card comes once the
    /// pointer rests, also where it has just clicked, and there it hears nothing for its first second.
    @Test
    func twoInARowTakeTwoClicks() async {
      let tool = NotchCard.permission("tool", "mcp__vortex__run", "command: psql \"{{prod-db}}\"")
      await notch.ask(tool, from: "agents")
      await notch.pass(.seconds(2))
      await notch.read(tool, from: "agents")
      notch.isPlaceTaken = true
      await notch.press("allow", from: "agents")
      await notch.takeBack("tool", from: "agents")
      await notch.ask(card, from: "secrets")
      await notch.pass(.seconds(10))
      #expect(notch.inSight == nil && notch.state.inMark.count == 1)
      notch.restPointer()
      await notch.pass(.milliseconds(1_250))
      #expect(notch.inSight == card.id)
      await notch.read(card, from: "secrets")
      await notch.press("allow", from: "secrets")
      #expect(await notch.answers(1) == ["agents": [.pressed(card: "tool", button: "allow")]])
      await notch.pass(.milliseconds(750))
      await notch.press("allow", from: "secrets")
      #expect(await notch.answers(2)["secrets"] == [.pressed(card: card.id, button: "allow")])
    }

    /// Until its end was in sight only Deny counts.
    @Test
    func unreadItCanOnlyBeDenied() async {
      await notch.ask(card, from: "secrets")
      await notch.pass(.seconds(2))
      await notch.press("allow", from: "secrets")
      #expect(notch.inSight == card.id)
      await notch.press("deny", from: "secrets")
      #expect(await notch.answers(1) == ["secrets": [.pressed(card: card.id, button: "deny")]])
    }

    /// He is away: it waits in the mark, comes out as he is back, and goes without a word once its 90 s are over.
    @Test
    func whoeverIsAwayFindsItIfThereIsTime() async {
      notch.leave()
      await notch.pass(.seconds(70))
      await notch.ask(card, from: "secrets")
      await notch.pass(.seconds(60))
      #expect(notch.inSight == nil && notch.state.inMark.count == 1)
      #expect(await notch.flashes(1) == 1)
      notch.comeBack()
      await notch.pass(.seconds(2))
      #expect(notch.inSight == card.id)
      await notch.takeBack(card.id, from: "secrets")
      #expect(notch.inSight == nil && notch.state.inMark.isEmpty)
    }
  }
#endif
