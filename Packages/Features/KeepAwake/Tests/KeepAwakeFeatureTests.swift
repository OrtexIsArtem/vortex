import ComposableArchitecture
import Foundation
import Testing
import VortexCore
import VortexPlatform

@testable import FeatureKeepAwake

/// A client's stream the test feeds: each call makes a new one, which also gets what was sent while none listened.
final class Feed<Value: Sendable>: Sendable {
  private let state = LockIsolated<(continuation: AsyncStream<Value>.Continuation?, pending: [Value])>((nil, []))

  func stream() -> AsyncStream<Value> {
    let (stream, continuation) = AsyncStream.makeStream(of: Value.self)
    state.withValue { state in
      for value in state.pending {
        continuation.yield(value)
      }
      state = (continuation, [])
    }
    return stream
  }

  func send(_ value: Value) {
    state.withValue { state in
      guard let continuation = state.continuation, case .enqueued = continuation.yield(value) else {
        state.pending.append(value)
        return
      }
    }
  }
}

/// The modes, the caption, the rule and the countdown, with substituted clients: nothing here runs `pmset`, `sudo` or
/// the administrator's prompt, and a call nobody expects fails the test.
@MainActor
struct KeepAwakeFeatureTests {
  typealias Feature = KeepAwakeFeature

  /// What the clients were asked, in order, since the last look.
  let calls = LockIsolated<[String]>([])
  let clock = TestClock()
  /// The rule is in place.
  let hasRule = LockIsolated(false)
  /// How macOS's prompt ends.
  let prompt = LockIsolated(AdminChange.done)
  /// How long the prompt shows, on the test clock; nil: it answers at once.
  let promptTime = LockIsolated<Duration?>(nil)
  /// Whether `sudo -n` works, with the rule in place.
  let sudoWorks = LockIsolated(true)
  /// macOS's SleepDisabled, whoever turned it on.
  let systemOn = LockIsolated(false)
  /// Vortex's record that it turned SleepDisabled on, which a crash leaves.
  let leftOn = LockIsolated(false)
  /// macOS's word that SleepDisabled changed, whoever changed it.
  let sleepFeed = Feed<Bool>()
  /// How long `sudo -n` takes, on the test clock; nil: it answers at once.
  let sudoTime = LockIsolated<Duration?>(nil)
  /// The power assertion is held, as IOKit holds it: asking again while held changes nothing.
  let assertionHeld = LockIsolated(false)
  let battery = Feed<Battery>()
  let lid = Feed<Bool>()
  let heat = Feed<Bool>()

  func makeStore() -> TestStoreOf<Feature> {
    let store = TestStore(initialState: Feature.State()) {
      Feature()
    } withDependencies: {
      [calls, clock, hasRule, prompt, promptTime, sudoWorks, systemOn, leftOn, sleepFeed, sudoTime, assertionHeld, battery, lid, heat] in
      $0.continuousClock = clock
      $0.powerClient.preventIdleSleep = { isOn in
        calls.withValue { $0.append("assertion \(isOn ? "on" : "off")") }
        assertionHeld.setValue(isOn)
      }
      $0.powerClient.battery = { battery.stream() }
      $0.powerClient.lidClosed = { lid.stream() }
      $0.powerClient.isOverheating = { heat.stream() }
      $0.systemClient.hasSleepRule = { hasRule.value }
      $0.systemClient.setSleepRule = { change, text in
        #expect(!text.isEmpty)
        let name = switch change {
        case .install: "prompt: install rule"
        case .installAndTurnOff: "prompt: install rule, sleep off"
        case .remove: "prompt: remove rule"
        }
        calls.withValue { $0.append(name) }
        if let time = promptTime.value { try? await clock.sleep(for: time) }
        guard prompt.value == .done else { return prompt.value }
        hasRule.setValue(change != .remove)
        // For sleep it goes off whoever set it; removing the rule, only Vortex's own.
        if change == .installAndTurnOff || (change == .remove && leftOn.value) {
          systemOn.setValue(false)
          leftOn.setValue(false)
        }
        return .done
      }
      $0.systemClient.isSleepDisabled = { systemOn.value }
      $0.systemClient.sleepDisabledChanges = { sleepFeed.stream() }
      $0.systemClient.setSleepDisabled = { isDisabled in
        // On already from outside: no sudo, no record. Off already: nothing to do.
        if isDisabled, !leftOn.value, systemOn.value { return true }
        if !isDisabled, !systemOn.value {
          leftOn.setValue(false)
          return true
        }
        calls.withValue { $0.append("sudo -n disablesleep \(isDisabled ? 1 : 0)") }
        if let time = sudoTime.value { try? await clock.sleep(for: time) }
        guard hasRule.value, sudoWorks.value else { return false }
        systemOn.setValue(isDisabled)
        leftOn.setValue(isDisabled)
        return true
      }
      $0.systemClient.undoSleepDisabledLeftOn = {
        guard leftOn.value else { return false }
        guard systemOn.value else {
          leftOn.setValue(false)
          return false
        }
        calls.withValue { $0.append("sudo -n disablesleep 0, left on") }
        guard hasRule.value, sudoWorks.value else { return true }
        systemOn.setValue(false)
        leftOn.setValue(false)
        return false
      }
      $0.systemClient.sleepNow = { calls.withValue { $0.append("sleep now") } }
      $0.systemClient.darkenBuiltInDisplay = { calls.withValue { $0.append("darken display") } }
    }
    store.exhaustivity = .off(showSkippedAssertions: false)
    return store
  }

  /// The cup as Home's strip shows it.
  func cup(_ store: TestStoreOf<Feature>) -> UtilityButtonState? {
    store.state.buttons[Feature.actionID]
  }

  /// The cup lit as `look` says, with `caption`'s words, shown or not.
  static func cup(_ look: UtilityButtonState.Look, _ caption: Feature.Caption, shows: Bool) -> UtilityButtonState {
    UtilityButtonState(look: look, title: caption.title, line: caption.line, showsCaption: shows)
  }

  /// The calls the effects made since the last look, once there are as many as `expected`, a second at most.
  func expectCalls(_ expected: [String], sourceLocation: SourceLocation = #_sourceLocation) async {
    for _ in 0..<200 where calls.value.count < expected.count {
      try? await Task.sleep(for: .milliseconds(5))
    }
    #expect(calls.value == expected, sourceLocation: sourceLocation)
    calls.setValue([])
  }

  /// Started, the automatic undo done and the cup read again.
  func start() async -> TestStoreOf<Feature> {
    let store = makeStore()
    await store.send(.started)
    await store.receive(\.sleepDisabledChanged)
    return store
  }

  /// Started and clicked to Stay awake, the calls looked at.
  func startAwake() async -> TestStoreOf<Feature> {
    let store = await start()
    await store.send(.buttonTapped)
    await expectCalls(["assertion on"])
    return store
  }

  /// Then to lid-closed mode, the rule in place.
  func startLidClosed() async -> TestStoreOf<Feature> {
    hasRule.setValue(true)
    let store = await startAwake()
    await store.send(.buttonTapped)
    await store.receive(\.sleepDisabled)
    await expectCalls(["sudo -n disablesleep 1"])
    #expect(store.state.mode == .lidClosed)
    return store
  }

  /// Stops it, and waits for what it set off.
  func stop(_ store: TestStoreOf<Feature>) async {
    await store.send(.stopped)
    await store.finish()
  }

  // MARK: - The cycle

  /// One click goes to the next mode, 1 → 2 → 3 → 1, and the cup is brighter with each: gray, a ring, filled.
  @Test
  func theCupCyclesThreeModesEachBrighter() async {
    hasRule.setValue(true)
    let store = await start()
    #expect(cup(store)?.look == .plain && store.state.mode == .standard)
    await store.send(.buttonTapped)
    #expect(cup(store)?.look == .ring && store.state.mode == .awake)
    await store.send(.buttonTapped)
    await store.receive(\.sleepDisabled)
    #expect(cup(store)?.look == .filled && store.state.mode == .lidClosed)
    await store.send(.buttonTapped)
    // The cup stays filled until SleepDisabled is off: the landing settles it.
    await store.receive(\.undone)
    #expect(cup(store)?.look == .plain && store.state.mode == .standard)
    await stop(store)
    #expect(cup(store) == nil)
  }

  /// After each click the caption beside the cup names the mode and says what it does, for 3 s; a new click starts the 3 s
  /// again. Then it shows only under the pointer, the same words.
  @Test
  func aCaptionNamesTheModeForAMomentAfterEachClick() async {
    hasRule.setValue(true)
    let store = await start()
    #expect(cup(store) == Self.cup(.plain, .mode(.standard), shows: false))
    await store.send(.buttonTapped)
    #expect(cup(store) == Self.cup(.ring, .mode(.awake), shows: true))
    await clock.advance(by: .seconds(2))
    await store.send(.buttonTapped)
    await store.receive(\.sleepDisabled)
    #expect(cup(store) == Self.cup(.filled, .mode(.lidClosed), shows: true))
    await clock.advance(by: .seconds(2))
    #expect(cup(store)?.showsCaption == true)
    await clock.advance(by: .seconds(1))
    await store.receive(\.captionEnded)
    #expect(cup(store) == Self.cup(.filled, .mode(.lidClosed), shows: false))
    await store.send(.buttonTapped)
    #expect(cup(store) == Self.cup(.plain, .mode(.standard), shows: true))
    await stop(store)
  }

  /// The captions say the owner's words: each mode's name and line, the line before the first password, and why lid-closed
  /// mode didn't turn on. Their English keys, as tests never read translations.
  @Test
  func theCaptionsSayEachModesNameAndLine() {
    let captions: [Feature.Caption] = [
      .mode(.standard), .mode(.awake), .mode(.lidClosed), .passwordOnce, .cancelled, .failed, .stillAwake,
      .passwordForSleep, .sleepCancelled, .sleepFailed,
    ]
    let words = captions.map { [$0.title.key, $0.line.key] }
    #expect(
      words == [
        ["Standard", "Your Mac sleeps as usual."],
        ["Stay awake", "Won't sleep while the lid is open."],
        ["Stay awake, lid closed", "Won't sleep, even with the lid closed, until you turn it off."],
        ["Stay awake, lid closed", "To keep your Mac awake with the lid closed, macOS asks for an administrator password once."],
        ["Stay awake", "The password wasn't entered, so your Mac still sleeps when the lid closes."],
        ["Stay awake", "It couldn't be turned on, so your Mac still sleeps when the lid closes."],
        [
          "Stay awake, lid closed",
          "Your Mac still won't sleep. Click again, and macOS asks for an administrator password to let it sleep.",
        ],
        ["Stay awake, lid closed", "To let your Mac sleep again, macOS asks for an administrator password once."],
        ["Stay awake, lid closed", "The password wasn't entered, so your Mac still won't sleep."],
        ["Stay awake, lid closed", "It couldn't be turned off, so your Mac still won't sleep."],
      ]
    )
  }

  /// Stay awake holds the power assertion and nothing more: no password, no SleepDisabled. When the utility stops, it
  /// lets the assertion go.
  @Test
  func stayAwakeHoldsOnlyTheAssertion() async {
    let store = await startAwake()
    #expect(store.state.mode == .awake && !store.state.isSwitching)
    await clock.advance(by: .seconds(60))
    #expect(calls.value.isEmpty)
    await stop(store)
    await expectCalls(["assertion off"])
  }

  // MARK: - Lid-closed mode and its rule

  /// The first time lid-closed mode turns on, the caption first says macOS asks for the password once, and keeps saying
  /// it while the prompt shows; the prompt installs the rule, then SleepDisabled comes on through it.
  @Test
  func theFirstTimeTheCaptionSaysThePasswordComesOnceThenThePromptInstallsTheRule() async {
    promptTime.setValue(.seconds(20))
    let store = await startAwake()
    await store.send(.buttonTapped)
    #expect(store.state.isSwitching && store.state.mode == .awake)
    #expect(cup(store) == Self.cup(.ring, .passwordOnce, shows: true))
    // The line comes first; macOS's prompt comes 1.5 s later.
    await clock.advance(by: .milliseconds(1400))
    try? await Task.sleep(for: .milliseconds(100))
    #expect(calls.value.isEmpty)
    await clock.advance(by: .milliseconds(100))
    await expectCalls(["prompt: install rule"])
    // Clicks wait for the prompt, and the line stays while it shows.
    await store.send(.buttonTapped)
    await clock.advance(by: .seconds(19))
    #expect(cup(store) == Self.cup(.ring, .passwordOnce, shows: true))
    await clock.advance(by: .seconds(1))
    await store.receive(\.ruleInstalled)
    await store.receive(\.sleepDisabled)
    await expectCalls(["sudo -n disablesleep 1"])
    #expect(store.state.mode == .lidClosed && store.state.hasRule && !store.state.isSwitching)
    #expect(cup(store) == Self.cup(.filled, .mode(.lidClosed), shows: true))
    await stop(store)
  }

  /// A stop while the line shows, before macOS's prompt comes, keeps the prompt away.
  @Test
  func aStopBeforeThePromptComesKeepsItAway() async {
    let store = await startAwake()
    await store.send(.buttonTapped)
    await clock.advance(by: .seconds(1))
    await stop(store)
    await expectCalls(["assertion off"])
    await clock.advance(by: .seconds(5))
    #expect(calls.value.isEmpty)
  }

  /// A cancelled prompt, or one that fails, keeps Stay awake, and the caption says why. One after the other: the cases
  /// would share the strip's entry if they ran at once.
  @Test
  func aPromptThatDoesntInstallTheRuleKeepsStayAwakeAndSaysWhy() async {
    for change in [AdminChange.cancelled, .failed] {
      prompt.setValue(change)
      let store = await startAwake()
      await store.send(.buttonTapped)
      await clock.advance(by: Feature.promptDelay)
      await store.receive(\.ruleInstalled)
      await expectCalls(["prompt: install rule"])
      #expect(store.state.mode == .awake && !store.state.isSwitching && !store.state.hasRule)
      #expect(cup(store) == Self.cup(.ring, change == .cancelled ? .cancelled : .failed, shows: true))
      await clock.advance(by: .seconds(3))
      await store.receive(\.captionEnded)
      #expect(cup(store) == Self.cup(.ring, .mode(.awake), shows: false))
      await stop(store)
      await expectCalls(["assertion off"])
    }
  }

  /// Once the rule is in place, lid-closed mode never asks again: `sudo -n` turns SleepDisabled on and off. When it
  /// fails anyway, Stay awake stays and the caption says why.
  @Test
  func withTheRuleInPlaceSudoRunsWithoutAsking() async {
    let store = await startLidClosed()
    await store.send(.buttonTapped)
    await expectCalls(["sudo -n disablesleep 0", "assertion off"])
    await store.send(.buttonTapped)
    await expectCalls(["assertion on"])
    await store.send(.buttonTapped)
    await store.receive(\.sleepDisabled)
    await expectCalls(["sudo -n disablesleep 1"])
    #expect(store.state.mode == .lidClosed)

    await store.send(.buttonTapped)
    await expectCalls(["sudo -n disablesleep 0", "assertion off"])
    await store.send(.buttonTapped)
    await expectCalls(["assertion on"])
    sudoWorks.setValue(false)
    await store.send(.buttonTapped)
    await store.receive(\.sleepDisabled)
    await expectCalls(["sudo -n disablesleep 1"])
    #expect(store.state.mode == .awake)
    #expect(cup(store) == Self.cup(.ring, .failed, shows: true))
    await stop(store)
  }

  /// Closing the lid in lid-closed mode darkens the built-in display; a lid closed already as the mode came on stays as
  /// it is.
  @Test
  func closingTheLidInLidClosedModeDarkensTheDisplay() async {
    lid.send(true)
    let store = await startLidClosed()
    await store.receive(\.lidChanged)
    lid.send(false)
    await store.receive(\.lidChanged)
    lid.send(true)
    await store.receive(\.lidChanged)
    await expectCalls(["darken display"])
    await stop(store)
  }

  /// «Remove permission» on its settings page removes the rule with the same prompt; lid-closed mode, which can't hold
  /// without it, becomes Stay awake. Cancelled, nothing changes.
  @Test
  func removingThePermissionTakesTheRuleAwayAndLidClosedModeBecomesStayAwake() async {
    let store = await startLidClosed()
    await store.send(.settingsShown)
    #expect(store.state.hasRule)
    prompt.setValue(.cancelled)
    await store.send(.removeRuleTapped)
    await store.receive(\.ruleRemoved)
    #expect(store.state.hasRule && store.state.mode == .lidClosed)
    prompt.setValue(.done)
    await store.send(.removeRuleTapped)
    await store.receive(\.ruleRemoved)
    await expectCalls(["prompt: remove rule", "prompt: remove rule"])
    #expect(!store.state.hasRule && store.state.mode == .awake && cup(store)?.look == .ring)
    await stop(store)
    await expectCalls(["assertion off"])
  }

  /// Clicks wait while SleepDisabled goes off, as they wait for the switch on: a second quick click from lid-closed mode
  /// would ask for an assertion still held, which changes nothing, and the late release would leave Stay awake without
  /// it.
  @Test
  func clicksWaitWhileSleepDisabledGoesOff() async {
    let store = await startLidClosed()
    sudoTime.setValue(.seconds(1))
    await store.send(.buttonTapped)
    await store.send(.buttonTapped)
    #expect(store.state.mode == .lidClosed && store.state.isSwitching && assertionHeld.value)
    await clock.advance(by: .seconds(1))
    await store.receive(\.undone)
    await expectCalls(["sudo -n disablesleep 0", "assertion off"])
    await store.send(.buttonTapped)
    await expectCalls(["assertion on"])
    #expect(store.state.mode == .awake && assertionHeld.value)
    await stop(store)
  }

  /// When `sudo -n` can't turn SleepDisabled off, the cup stays filled, as the Mac does stay awake, and the caption says
  /// it still won't sleep; the next click asks for the password, once, which installs a rule that works and turns
  /// SleepDisabled off. Cancelled, the caption says so, and the cup stays filled.
  @Test
  func anUndoThatFailsKeepsTheCupFilledAndAsksForThePasswordNext() async {
    let store = await startLidClosed()
    sudoWorks.setValue(false)
    await store.send(.buttonTapped)
    await store.receive(\.undone)
    await expectCalls(["sudo -n disablesleep 0"])
    #expect(store.state.mode == .lidClosed && store.state.isStillAwake)
    #expect(cup(store) == Self.cup(.filled, .stillAwake, shows: true))
    await clock.advance(by: .seconds(3))
    await store.receive(\.captionEnded)
    #expect(cup(store) == Self.cup(.filled, .stillAwake, shows: false))

    prompt.setValue(.cancelled)
    await store.send(.buttonTapped)
    #expect(cup(store) == Self.cup(.filled, .passwordForSleep, shows: true))
    await clock.advance(by: Feature.promptDelay)
    await store.receive(\.sleepAllowed)
    #expect(store.state.mode == .lidClosed && cup(store) == Self.cup(.filled, .sleepCancelled, shows: true))
    prompt.setValue(.done)
    await store.send(.buttonTapped)
    await clock.advance(by: Feature.promptDelay)
    await store.receive(\.sleepAllowed)
    await expectCalls(["prompt: install rule, sleep off", "prompt: install rule, sleep off", "assertion off"])
    #expect(store.state.mode == .standard && !store.state.isStillAwake && store.state.hasRule)
    #expect(cup(store) == Self.cup(.plain, .mode(.standard), shows: true))
    await stop(store)
  }

  /// At a countdown's end an undo that fails lets nothing sleep: `sleepnow` can't while SleepDisabled is on, so the cup
  /// stays filled and says so instead.
  @Test
  func aCountdownWhoseUndoFailsDoesntSleep() async {
    let store = await startLidClosed()
    sudoWorks.setValue(false)
    battery.send(Battery(level: 5, isOnBattery: true))
    await store.receive(\.batteryChanged)
    for _ in 1...10 {
      await clock.advance(by: .seconds(1))
      await store.receive(\.tick)
    }
    await store.receive(\.undone)
    await expectCalls(["sudo -n disablesleep 0", "assertion off"])
    #expect(store.state.mode == .lidClosed && store.state.isStillAwake && store.state.cover == nil)
    #expect(cup(store) == Self.cup(.filled, .stillAwake, shows: true))
    await stop(store)
  }

  /// SleepDisabled that Vortex left on and still can't turn off as the utility starts shows as the filled cup.
  @Test
  func whatVortexLeftOnAndCantUndoShowsAsTheFilledCup() async {
    systemOn.setValue(true)
    leftOn.setValue(true)
    let store = await start()
    await expectCalls(["sudo -n disablesleep 0, left on"])
    #expect(store.state.mode == .lidClosed && cup(store)?.look == .filled)
    await stop(store)
  }

  // MARK: - The cup mirrors macOS

  /// At start the cup mirrors macOS: SleepDisabled on, whoever turned it on, is the filled cup, with no assertion or
  /// record of Vortex's; off, Standard.
  @Test
  func atStartTheCupMirrorsMacOS() async {
    systemOn.setValue(true)
    let store = await start()
    #expect(store.state.mode == .lidClosed && cup(store) == Self.cup(.filled, .mode(.lidClosed), shows: false))
    #expect(!store.state.holdsAssertion && !leftOn.value)
    await stop(store)
    #expect(calls.value.isEmpty && systemOn.value)
    systemOn.setValue(false)
    let next = await start()
    #expect(next.state.mode == .standard && cup(next)?.look == .plain)
    await stop(next)
  }

  /// SleepDisabled turned on outside Vortex makes lid-closed mode at once, from Standard and from Stay awake, without a
  /// caption of its own or an assertion taken: the lid's watch starts, and closing the lid darkens the display. Turned
  /// off again outside, an outside lid-closed mode leaves Standard.
  @Test
  func sleepDisabledTurnedOnOutsideMakesLidClosedMode() async {
    let store = await start()
    systemOn.setValue(true)
    sleepFeed.send(true)
    await store.receive(\.sleepDisabledChanged)
    #expect(store.state.mode == .lidClosed && cup(store) == Self.cup(.filled, .mode(.lidClosed), shows: false))
    lid.send(false)
    await store.receive(\.lidChanged)
    lid.send(true)
    await store.receive(\.lidChanged)
    await expectCalls(["darken display"])
    systemOn.setValue(false)
    sleepFeed.send(false)
    await store.receive(\.sleepDisabledChanged)
    #expect(store.state.mode == .standard && cup(store)?.look == .plain)

    await store.send(.buttonTapped)
    await expectCalls(["assertion on"])
    systemOn.setValue(true)
    sleepFeed.send(true)
    await store.receive(\.sleepDisabledChanged)
    #expect(store.state.mode == .lidClosed && assertionHeld.value && calls.value.isEmpty)
    await stop(store)
  }

  /// SleepDisabled turned off outside Vortex while Vortex's own lid-closed mode is on leaves Stay awake, as Vortex still
  /// holds its assertion: the heat's countdown ends with lid-closed mode.
  @Test
  func sleepDisabledTurnedOffOutsideLeavesStayAwakeFromVortexsOwnLidClosedMode() async {
    let store = await startLidClosed()
    heat.send(true)
    await store.receive(\.heatChanged)
    #expect(store.state.countdown?.reason == .heat)
    systemOn.setValue(false)
    sleepFeed.send(false)
    await store.receive(\.sleepDisabledChanged)
    #expect(store.state.mode == .awake && assertionHeld.value && store.state.countdown == nil && store.state.cover == nil)
    #expect(cup(store)?.look == .ring && calls.value.isEmpty)
    await stop(store)
  }

  /// While a switch is under way, macOS's word waits: the mode settles as the switch lands.
  @Test
  func duringASwitchMacOSsWordWaitsForItsLanding() async {
    hasRule.setValue(true)
    let store = await startAwake()
    sudoTime.setValue(.seconds(1))
    await store.send(.buttonTapped)
    sleepFeed.send(true)
    await store.receive(\.sleepDisabledChanged)
    #expect(store.state.mode == .awake && store.state.isSwitching)
    await clock.advance(by: .seconds(1))
    await store.receive(\.sleepDisabled)
    #expect(store.state.mode == .lidClosed && !store.state.isSwitching)
    await stop(store)
  }

  /// A click that finds macOS other than the cup shows only brings the cup to the truth, with that mode's caption:
  /// nothing switches.
  @Test
  func aStaleClickOnlyShowsTheTruth() async {
    hasRule.setValue(true)
    let store = await start()
    systemOn.setValue(true)
    await store.send(.buttonTapped)
    #expect(store.state.mode == .lidClosed && cup(store) == Self.cup(.filled, .mode(.lidClosed), shows: true))
    #expect(!store.state.isSwitching && !store.state.holdsAssertion)
    await clock.advance(by: .seconds(3))
    await store.receive(\.captionEnded)
    #expect(calls.value.isEmpty && systemOn.value)
    await stop(store)
  }

  /// A click on a filled cup turns SleepDisabled off for real, whoever turned it on: with the rule, by `sudo -n`, to
  /// Standard.
  @Test
  func aClickOnAnOutsideFilledCupTurnsItOffWithTheRule() async {
    hasRule.setValue(true)
    systemOn.setValue(true)
    let store = await start()
    await store.send(.buttonTapped)
    await store.receive(\.undone)
    await expectCalls(["sudo -n disablesleep 0"])
    #expect(!systemOn.value && store.state.mode == .standard)
    #expect(cup(store) == Self.cup(.plain, .mode(.standard), shows: true))
    await stop(store)
  }

  /// Without the rule, the password, once: the line first, macOS's prompt 1.5 s later, one prompt that installs the
  /// rule and turns SleepDisabled off, then Standard; no password after that, either way.
  @Test
  func aClickOnAnOutsideFilledCupWithoutTheRuleAsksThePasswordOnce() async {
    systemOn.setValue(true)
    let store = await start()
    await store.send(.buttonTapped)
    #expect(store.state.isSwitching && cup(store) == Self.cup(.filled, .passwordForSleep, shows: true))
    await clock.advance(by: .milliseconds(1400))
    try? await Task.sleep(for: .milliseconds(100))
    #expect(calls.value.isEmpty)
    await clock.advance(by: .milliseconds(100))
    await store.receive(\.sleepAllowed)
    await expectCalls(["prompt: install rule, sleep off"])
    #expect(!systemOn.value && hasRule.value && store.state.mode == .standard)
    #expect(cup(store) == Self.cup(.plain, .mode(.standard), shows: true))

    await store.send(.buttonTapped)
    await expectCalls(["assertion on"])
    await store.send(.buttonTapped)
    await store.receive(\.sleepDisabled)
    await store.send(.buttonTapped)
    await store.receive(\.undone)
    await expectCalls(["sudo -n disablesleep 1", "sudo -n disablesleep 0", "assertion off"])
    await stop(store)
  }

  /// Cancelled, or failed, the password for sleep leaves the cup filled with a caption that says why, and the next
  /// click asks again the same way.
  @Test
  func aPasswordForSleepThatIsCancelledOrFailsLeavesTheCupFilled() async {
    systemOn.setValue(true)
    let store = await start()
    for (change, caption) in [(AdminChange.cancelled, Feature.Caption.sleepCancelled), (.failed, .sleepFailed)] {
      prompt.setValue(change)
      await store.send(.buttonTapped)
      await clock.advance(by: Feature.promptDelay)
      await store.receive(\.sleepAllowed)
      await expectCalls(["prompt: install rule, sleep off"])
      #expect(systemOn.value && store.state.mode == .lidClosed && cup(store) == Self.cup(.filled, caption, shows: true))
    }
    await stop(store)
  }

  /// A prompt that is cancelled reads macOS again as it lands: SleepDisabled turned off outside meanwhile gives the mode
  /// it leaves, with that mode's caption, not "still won't sleep" (P1a).
  @Test
  func aCancelledPasswordForSleepFindsSleepDisabledTurnedOffMeanwhile() async {
    systemOn.setValue(true)
    promptTime.setValue(.seconds(5))
    prompt.setValue(.cancelled)
    let store = await start()
    await store.send(.buttonTapped)
    await clock.advance(by: Feature.promptDelay)
    systemOn.setValue(false)
    sleepFeed.send(false)
    await store.receive(\.sleepDisabledChanged)
    await clock.advance(by: .seconds(5))
    await store.receive(\.sleepAllowed)
    #expect(store.state.mode == .standard && cup(store) == Self.cup(.plain, .mode(.standard), shows: true))
    await stop(store)
  }

  /// The first install prompt, cancelled, reads macOS again too: SleepDisabled turned on outside meanwhile gives
  /// lid-closed mode, with its caption, not "still sleeps when the lid closes" (P1b).
  @Test
  func aCancelledFirstPromptFindsSleepDisabledTurnedOnMeanwhile() async {
    promptTime.setValue(.seconds(5))
    prompt.setValue(.cancelled)
    let store = await startAwake()
    await store.send(.buttonTapped)
    await clock.advance(by: Feature.promptDelay)
    systemOn.setValue(true)
    sleepFeed.send(true)
    await store.receive(\.sleepDisabledChanged)
    await clock.advance(by: .seconds(5))
    await store.receive(\.ruleInstalled)
    #expect(store.state.mode == .lidClosed && cup(store) == Self.cup(.filled, .mode(.lidClosed), shows: true))
    await stop(store)
  }

  /// When the utility stops, an outside SleepDisabled stays: no sudo, and only the assertion goes, held as it was. Started
  /// again, the cup is filled.
  @Test
  func stoppingLeavesAnOutsideSleepDisabledAndStartingShowsItAgain() async {
    let store = await startAwake()
    systemOn.setValue(true)
    sleepFeed.send(true)
    await store.receive(\.sleepDisabledChanged)
    await stop(store)
    await expectCalls(["assertion off"])
    #expect(systemOn.value)
    let next = await start()
    #expect(next.state.mode == .lidClosed && cup(next)?.look == .filled && calls.value.isEmpty)
    await stop(next)
  }

  /// In a lid-closed mode turned on outside Vortex the countdowns run only with the rule, as their end turns
  /// SleepDisabled off: without it none comes, for the battery or the heat; with it the countdown, then off, then sleep.
  @Test
  func inAnOutsideLidClosedModeCountdownsRunOnlyWithTheRule() async {
    systemOn.setValue(true)
    let store = await start()
    battery.send(Battery(level: 15, isOnBattery: true))
    await store.receive(\.batteryChanged)
    heat.send(true)
    await store.receive(\.heatChanged)
    #expect(store.state.countdown == nil)

    hasRule.setValue(true)
    battery.send(Battery(level: 14, isOnBattery: true))
    await store.receive(\.batteryChanged)
    #expect(store.state.countdown?.reason == .battery(15))
    for _ in 1...10 {
      await clock.advance(by: .seconds(1))
      await store.receive(\.tick)
    }
    await store.receive(\.undone)
    await expectCalls(["sudo -n disablesleep 0", "sleep now"])
    #expect(!systemOn.value && store.state.mode == .standard)
    await stop(store)
  }

  /// A battery's countdown under way ends as SleepDisabled comes on outside Vortex without the rule, as Vortex couldn't
  /// carry it out; Vortex's assertion stays (P2).
  @Test
  func aCountdownEndsAsLidClosedModeComesOnOutsideWithoutTheRule() async {
    let store = await startAwake()
    battery.send(Battery(level: 15, isOnBattery: true))
    await store.receive(\.batteryChanged)
    #expect(store.state.countdown?.reason == .battery(15))
    systemOn.setValue(true)
    sleepFeed.send(true)
    await store.receive(\.sleepDisabledChanged)
    #expect(store.state.mode == .lidClosed && store.state.countdown == nil && store.state.cover == nil)
    #expect(assertionHeld.value)
    await clock.advance(by: .seconds(15))
    #expect(calls.value.isEmpty)
    await stop(store)
  }

  /// While «Remove permission»'s prompt shows, clicks wait: one that turned lid-closed mode on meanwhile would leave
  /// Vortex's own SleepDisabled on without the rule, which nothing but the password could turn off (P5).
  @Test
  func clicksWaitWhileTheRemovePromptShows() async {
    hasRule.setValue(true)
    promptTime.setValue(.seconds(5))
    let store = await startAwake()
    await store.send(.settingsShown)
    await store.send(.removeRuleTapped)
    await store.send(.buttonTapped)
    #expect(store.state.mode == .awake && !store.state.isSwitching)
    await clock.advance(by: .seconds(5))
    await store.receive(\.ruleRemoved)
    await expectCalls(["prompt: remove rule"])
    #expect(!hasRule.value && !systemOn.value && !leftOn.value && store.state.mode == .awake)
    await stop(store)
  }

  /// «Remove permission» takes the rule away and leaves an outside SleepDisabled on: the cup stays filled.
  @Test
  func removingThePermissionLeavesAnOutsideSleepDisabled() async {
    hasRule.setValue(true)
    systemOn.setValue(true)
    let store = await start()
    await store.send(.settingsShown)
    await store.send(.removeRuleTapped)
    await store.receive(\.ruleRemoved)
    await expectCalls(["prompt: remove rule"])
    #expect(systemOn.value && !hasRule.value && store.state.mode == .lidClosed && cup(store)?.look == .filled)
    await stop(store)
  }

  // MARK: - Low battery and heat

  /// On battery at 15% or less, in Stay awake, the countdown covers the window; with no Cancel within 10 s the mode goes
  /// back to Standard, which lets the assertion go, and then the Mac sleeps.
  @Test
  func atFifteenPercentTheCountdownEndsInSleep() async {
    let store = await startAwake()
    battery.send(Battery(level: 16, isOnBattery: true))
    await store.receive(\.batteryChanged)
    #expect(store.state.countdown == nil && store.state.cover == nil)
    battery.send(Battery(level: 15, isOnBattery: true))
    await store.receive(\.batteryChanged)
    #expect(store.state.countdown == Feature.Countdown(reason: .battery(15), secondsLeft: 10))
    #expect(store.state.cover == WindowCover(feature: "keepawake"))
    for second in 1...9 {
      await clock.advance(by: .seconds(1))
      await store.receive(\.tick)
      #expect(store.state.countdown?.secondsLeft == 10 - second)
    }
    #expect(calls.value.isEmpty)
    await clock.advance(by: .seconds(1))
    await store.receive(\.tick)
    #expect(store.state.mode == .standard && store.state.countdown == nil && store.state.cover == nil)
    // The cup shows Standard, and so do its words under the pointer.
    #expect(cup(store) == Self.cup(.plain, .mode(.standard), shows: false))
    await expectCalls(["assertion off", "sleep now"])
    await stop(store)
  }

  /// In lid-closed mode the countdown's end turns SleepDisabled off before the Mac sleeps, as it couldn't sleep before.
  @Test
  func inLidClosedModeTheCountdownTurnsSleepDisabledOffBeforeTheMacSleeps() async {
    let store = await startLidClosed()
    battery.send(Battery(level: 9, isOnBattery: true))
    await store.receive(\.batteryChanged)
    #expect(store.state.countdown?.reason == .battery(10))
    for _ in 1...10 {
      await clock.advance(by: .seconds(1))
      await store.receive(\.tick)
    }
    await expectCalls(["sudo -n disablesleep 0", "assertion off", "sleep now"])
    await stop(store)
  }

  /// Cancel keeps the mode, and the countdown comes again at 10% and at 5%, then no more; plugged in, it starts over at
  /// 15%, and a battery's countdown under way ends.
  @Test
  func cancelKeepsTheModeAndTheCountdownComesAgainAtTenAndFive() async {
    let store = await startAwake()
    for (levels, alarm) in [([15], 15), ([12, 10], 10), ([7, 5], 5)] {
      for level in levels {
        battery.send(Battery(level: level, isOnBattery: true))
        await store.receive(\.batteryChanged)
      }
      #expect(store.state.countdown == Feature.Countdown(reason: .battery(alarm), secondsLeft: 10))
      await store.send(.cancelTapped)
      #expect(store.state.countdown == nil && store.state.cover == nil && store.state.mode == .awake)
    }
    battery.send(Battery(level: 3, isOnBattery: true))
    await store.receive(\.batteryChanged)
    #expect(store.state.countdown == nil && store.state.batteryAlarm == nil)

    battery.send(Battery(level: 3, isOnBattery: false))
    await store.receive(\.batteryChanged)
    #expect(store.state.batteryAlarm == 15)
    battery.send(Battery(level: 14, isOnBattery: true))
    await store.receive(\.batteryChanged)
    #expect(store.state.countdown?.reason == .battery(15))
    battery.send(Battery(level: 14, isOnBattery: false))
    await store.receive(\.batteryChanged)
    #expect(store.state.countdown == nil && store.state.cover == nil && store.state.mode == .awake)
    await clock.advance(by: .seconds(30))
    #expect(calls.value.isEmpty)
    await stop(store)
  }

  /// The Mac running hot brings the countdown in lid-closed mode only, as its thermal state turns critical: in Stay
  /// awake nothing happens.
  @Test
  func heatBringsTheCountdownInLidClosedModeOnly() async {
    let store = await startAwake()
    await store.send(.heatChanged(isHot: true))
    #expect(store.state.countdown == nil)
    hasRule.setValue(true)
    heat.send(false)
    await store.send(.buttonTapped)
    await store.receive(\.sleepDisabled)
    await store.receive(\.heatChanged)
    #expect(store.state.countdown == nil)
    heat.send(true)
    await store.receive(\.heatChanged)
    #expect(store.state.countdown == Feature.Countdown(reason: .heat, secondsLeft: 10))
    #expect(store.state.cover == WindowCover(feature: "keepawake"))
    // Cancelled, it doesn't come back while the Mac stays hot.
    await store.send(.cancelTapped)
    heat.send(true)
    await store.receive(\.heatChanged)
    #expect(store.state.countdown == nil && store.state.mode == .lidClosed)
    await stop(store)
  }

  /// The countdown never takes the place of another feature's cover, as keyboard cleaning's lock screen, whose only way
  /// to unlock it would hide; the next battery notification tries again once that cover is down.
  @Test
  func theCountdownNeverTakesAnotherFeaturesCover() async {
    let store = await startAwake()
    let lock = WindowCover(feature: "keyboard", holdsKeyboard: true)
    @Shared(.windowCover) var cover
    $cover.withLock { $0 = lock }
    battery.send(Battery(level: 15, isOnBattery: true))
    await store.receive(\.batteryChanged)
    #expect(store.state.countdown == nil && store.state.cover == lock)
    $cover.withLock { $0 = nil }
    battery.send(Battery(level: 15, isOnBattery: true))
    await store.receive(\.batteryChanged)
    #expect(store.state.countdown?.reason == .battery(15) && store.state.cover == WindowCover(feature: "keepawake"))
    await stop(store)
  }

  /// A hot spell counts as seen only once its countdown starts: one that comes while another cover is up, or during a
  /// battery's countdown, counts down at the next notification instead of being lost.
  @Test
  func aHotSpellThatCouldntCountDownYetIsntLost() async {
    let store = await startLidClosed()
    heat.send(false)
    await store.receive(\.heatChanged)
    battery.send(Battery(level: 15, isOnBattery: true))
    await store.receive(\.batteryChanged)
    #expect(store.state.countdown?.reason == .battery(15))
    heat.send(true)
    await store.receive(\.heatChanged)
    #expect(store.state.countdown?.reason == .battery(15))
    await store.send(.cancelTapped)
    battery.send(Battery(level: 14, isOnBattery: true))
    await store.receive(\.batteryChanged)
    #expect(store.state.countdown?.reason == .heat)
    await store.send(.cancelTapped)

    // Cooled, then hot again under another feature's cover: the countdown waits for the cover to go.
    heat.send(false)
    await store.receive(\.heatChanged)
    @Shared(.windowCover) var cover
    $cover.withLock { $0 = WindowCover(feature: "keyboard", holdsKeyboard: true) }
    heat.send(true)
    await store.receive(\.heatChanged)
    #expect(store.state.countdown == nil)
    $cover.withLock { $0 = nil }
    battery.send(Battery(level: 13, isOnBattery: true))
    await store.receive(\.batteryChanged)
    #expect(store.state.countdown?.reason == .heat)
    await stop(store)
  }

  // MARK: - Always back to Standard

  /// At launch the mode is Standard, and SleepDisabled goes off only if Vortex turned it on and a crash left it on: one
  /// set outside Vortex stays, the rule in place or not.
  @Test
  func theLaunchTurnsOffOnlyWhatVortexLeftOn() async {
    hasRule.setValue(true)
    let store = await start()
    #expect(calls.value.isEmpty && store.state.mode == .standard)
    await stop(store)
    systemOn.setValue(true)
    leftOn.setValue(true)
    let next = await start()
    await expectCalls(["sudo -n disablesleep 0, left on"])
    #expect(!leftOn.value && next.state.mode == .standard && cup(next)?.look == .plain)
    await stop(next)
  }

  /// When the utility stops, turned off or removed, the mode goes back to Standard: SleepDisabled off, the assertion
  /// gone, a countdown ended without sleep, the cup taken out of the strip.
  @Test
  func stoppingGoesBackToStandard() async {
    let store = await startLidClosed()
    battery.send(Battery(level: 5, isOnBattery: true))
    await store.receive(\.batteryChanged)
    #expect(store.state.cover != nil)
    await stop(store)
    await expectCalls(["sudo -n disablesleep 0, left on", "assertion off"])
    #expect(store.state.mode == .standard && store.state.cover == nil && cup(store) == nil)
    await clock.advance(by: .seconds(30))
    #expect(calls.value.isEmpty)
  }

  /// Stopped, as Remove does, it says that the rule stays on the Mac and which command deletes it, until it starts again.
  /// Without the rule nothing stays, and nothing is said.
  @Test
  func stoppedItSaysThatTheRuleStays() async {
    @Shared(.leftovers) var leftovers
    let store = await start()
    await stop(store)
    #expect(leftovers.isEmpty)
    await store.send(.started)
    hasRule.setValue(true)
    await stop(store)
    #expect(leftovers[Feature.id]?.command == "sudo rm /etc/sudoers.d/vortex-stay-awake-\(getuid())")
    #expect(leftovers[Feature.id]?.text.isEmpty == false)
    await store.send(.started)
    #expect(leftovers.isEmpty)
    await stop(store)
  }

  /// «Remove permission»'s prompt, answered once the utility has stopped, takes the rule, and what was said of it.
  @Test
  func thePermissionRemovedAfterTheStopLeavesNothingToSay() async {
    @Shared(.leftovers) var leftovers
    hasRule.setValue(true)
    promptTime.setValue(.seconds(5))
    let store = await start()
    await store.send(.settingsShown)
    await store.send(.removeRuleTapped)
    await store.send(.stopped)
    #expect(leftovers[Feature.id] != nil)
    await clock.advance(by: .seconds(5))
    await store.receive(\.ruleRemoved)
    #expect(leftovers.isEmpty)
    await store.finish()
  }

  /// A switch that lands after the utility stopped turns SleepDisabled off again, and changes nothing else. Stopping
  /// outside lid-closed mode leaves SleepDisabled alone, as Vortex didn't turn it on.
  @Test
  func aSwitchThatLandsAfterTheStopIsUndone() async {
    hasRule.setValue(true)
    let store = await startAwake()
    await store.send(.stopped)
    await store.finish()
    await expectCalls(["assertion off"])
    // The switch that lands now turned SleepDisabled on as Vortex's own, its record written.
    systemOn.setValue(true)
    leftOn.setValue(true)
    await store.send(.sleepDisabled(true))
    await store.finish()
    await expectCalls(["sudo -n disablesleep 0, left on"])
    #expect(store.state.mode == .standard && cup(store) == nil)
  }
}
