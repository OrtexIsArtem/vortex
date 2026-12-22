import AppKit
import ComposableArchitecture
import Foundation
import Testing

@testable import VortexPlatform

/// Sleep and wake as macOS tells them, through NSWorkspace's notifications: here posted inside this test process only.
struct PowerEventsTests {
  @Test
  func powerEventsFollowMacOSSleepAndWake() async {
    let events = SystemClient.liveValue.powerEvents()
    let received = Task {
      var all: [PowerEvent] = []
      for await event in events {
        all.append(event)
        if all.count == 2 { break }
      }
      return all
    }
    let center = NSWorkspace.shared.notificationCenter
    center.post(name: NSWorkspace.willSleepNotification, object: nil)
    center.post(name: NSWorkspace.didWakeNotification, object: nil)
    #expect(await received.value == [.willSleep, .didWake])
  }
}

/// Whether the display of the Mac that runs this is on or asleep.
struct DisplaysOnTests {
  @Test(.timeLimit(.minutes(1)))
  func itReturnsOnceTheDisplaysAreOn() async {
    let isOn = LockIsolated(false)
    let wait = Task {
      await SystemClient.liveValue.displaysOn()
      isOn.setValue(true)
    }
    while !isOn.value, !Task.isCancelled {
      NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.screensDidWakeNotification, object: nil)
      await Task.yield()
    }
    wait.cancel()
  }
}

struct RelaunchTests {
  @Test
  func theHelperWaitsForThisProcessThenOpensTheApp() {
    let arguments = Relaunch.arguments(pid: 4242, bundlePath: "/Applications/Vortex.app")
    #expect(arguments.count == 3)
    #expect(arguments[0] == "-c")
    #expect(arguments[1].contains("while kill -0 4242 2>/dev/null"))
    #expect(arguments[1].hasSuffix("open \"$0\""))
    #expect(arguments[2] == "/Applications/Vortex.app")
  }

  /// A quit that was cancelled leaves the process running: the helper gives up after about 10 s and opens nothing.
  @Test
  func theHelperGivesUpAfterAboutTenSecondsWithoutOpening() throws {
    let script = Relaunch.arguments(pid: 4242, bundlePath: "/Applications/Vortex.app")[1]
    #expect(Relaunch.checks == 100)
    #expect(script.contains("[ $n -gt 100 ] && exit 0; sleep 0.1"))
    // Giving up exits inside the loop, before `open`.
    let exit = try #require(script.range(of: "exit 0"))
    let open = try #require(script.range(of: "open"))
    #expect(exit.lowerBound < open.lowerBound)
  }

  @Test
  func theBundlePathNeverGoesIntoTheScript() {
    let path = "/tmp/a \"b\" $(c)/Vortex.app"
    let arguments = Relaunch.arguments(pid: 1, bundlePath: path)
    #expect(!arguments[1].contains(path))
    #expect(arguments[2] == path)
  }

  /// The reopen after System Settings' «Quit & Reopen» uses this helper: `open` without `-n`, so a Vortex System Settings
  /// opened first is not doubled.
  @Test
  func theHelperOpensWithoutANewInstance() {
    let script = Relaunch.arguments(pid: 4242, bundlePath: "/Applications/Vortex.app")[1]
    #expect(!script.contains("-n"))
    #expect(script.components(separatedBy: "open").count == 2)
  }
}

/// Which quits bring Vortex back by itself: only the one System Settings asks for after «Quit & Reopen».
struct QuitRequestTests {
  @Test
  func systemSettingsQuitReopens() {
    #expect(QuitRequest.reopens(senderBundleID: "com.apple.systempreferences"))
  }

  @Test(arguments: [
    // Vortex's own Quit and ⌘Q: no Apple event.
    nil,
    // Logout and shutdown.
    "com.apple.loginwindow",
    // A newer Vortex taking over, and QA's build of it.
    "io.github.ortexisartem.vortex",
    "io.github.ortexisartem.vortex.check",
    // Any other app, and near misses of System Settings' id.
    "com.apple.ActivityMonitor",
    "com.apple.Terminal",
    "com.apple.systempreferences.extension",
    "COM.APPLE.SYSTEMPREFERENCES",
    "",
  ] as [String?])
  func everyOtherQuitJustQuits(sender: String?) {
    #expect(!QuitRequest.reopens(senderBundleID: sender))
  }

  /// Outside an Apple event, as under `swift test`, there is no sender, so nothing reopens.
  @MainActor
  @Test
  func withNoQuitEventThereIsNoSender() {
    #expect(QuitRequest.currentSenderBundleID() == nil)
  }
}

/// Vortex's own quits, ⌘Q's among them, end in `OwnQuit.terminate()`: AppKit's terminate, except while another app's
/// quit is held, whose later answer AppKit waits for: a terminate then would end Vortex at once, before the settings
/// write the shell waits for.
@MainActor
struct OwnQuitTests {
  /// Cancels every quit AppKit asks it about, and counts them: without a delegate, a terminate ends the test process.
  final class CancellingDelegate: NSObject, NSApplicationDelegate {
    var asked = 0

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
      asked += 1
      return .terminateCancel
    }
  }

  @Test
  func anOwnQuitLeavesAHeldQuitToEndVortex() {
    let app = NSApplication.shared
    let delegate = CancellingDelegate()
    let before = app.delegate
    app.delegate = delegate
    defer {
      app.delegate = before
      OwnQuit.isHeld = false
    }
    OwnQuit.isHeld = true
    OwnQuit.terminate()
    app.quitVortex(nil)
    #expect(delegate.asked == 0)
    OwnQuit.isHeld = false
    OwnQuit.terminate()
    app.quitVortex(nil)
    #expect(delegate.asked == 2)
  }
}

/// The rule that lets Vortex turn SleepDisabled on and off: as narrow as sudoers allows, checked before it is in place,
/// and run without ever asking for a password.
struct SleepRuleTests {
  /// The rule names this user alone and exactly the two commands, as root, without a password.
  @Test
  func theRuleIsTheTwoCommandsForThisUserOnly() {
    #expect(
      SleepRule.line(user: "artem")
        == "artem ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 1, /usr/bin/pmset -a disablesleep 0"
    )
    #expect(SleepRule.line(user: "j.doe-2_x") != nil)
  }

  /// A name sudoers could read as more than a user, or that would break the script, gets no rule.
  @Test(arguments: ["", "ALL", "%admin", "#501", "a b", "a'b", "a,b", "a\nb", "-a", "a:b"])
  func aNameSudoersCouldMisreadGetsNoRule(user: String) {
    #expect(SleepRule.line(user: user) == nil)
  }

  /// Installing writes the rule to a file of its own in sudoers.d, which sudo skips while its name has a dot, owned by
  /// root:wheel with mode 0440; visudo checks it before it is moved in place, and a check that fails stops the script,
  /// which then deletes the file.
  @Test
  func theRuleIsCheckedBeforeItIsMovedInPlace() throws {
    let line = try #require(SleepRule.line(user: "artem"))
    let script = SleepRule.installScript(line: line, uid: 501)
    #expect(script.hasPrefix("set -e\n"))
    #expect(script.contains("mktemp /private/etc/sudoers.d/.vortex-stay-awake-501.XXXXXX"))
    #expect(script.contains("trap '/bin/rm -f \"$t\"' EXIT"))
    #expect(script.contains("'\(line)' > \"$t\""))
    let steps = [
      "chown root:wheel \"$t\"", "chmod 0440 \"$t\"", "visudo -cf \"$t\"",
      "mv -f \"$t\" /private/etc/sudoers.d/vortex-stay-awake-501",
    ]
    let places = try steps.map { try #require(script.range(of: $0)).lowerBound }
    #expect(places == places.sorted())
  }

  /// Each macOS user has a rule file of their own, without a dot, so another user's install never replaces it.
  @Test
  func eachUserHasARuleOfTheirOwn() {
    #expect(SleepRule.path(uid: 501) == "/private/etc/sudoers.d/vortex-stay-awake-501")
    #expect(SleepRule.path(uid: 502) != SleepRule.path(uid: 501))
    #expect(!SleepRule.path(uid: 501).split(separator: "/").last!.contains("."))
  }

  /// Removing it turns SleepDisabled off first only while Vortex's record says Vortex turned it on, as nothing could
  /// turn that off without the rule; an outside one stays.
  @Test
  func removingTheRuleTurnsOffOnlyWhatVortexTurnedOn() throws {
    let rm = "/bin/rm -f /private/etc/sudoers.d/vortex-stay-awake-501"
    let own = try #require(SleepRule.script(.remove, user: "artem", uid: 501, turnsOff: SleepRule.turnsOff(.remove, ownsSleepDisabled: true)))
    let off = try #require(own.range(of: "/usr/bin/pmset -a disablesleep 0"))
    #expect(off.lowerBound < (try #require(own.range(of: rm))).lowerBound)
    let outside = try #require(SleepRule.script(.remove, user: "artem", uid: 501, turnsOff: SleepRule.turnsOff(.remove, ownsSleepDisabled: false)))
    #expect(outside == rm)
  }

  /// The one password for a Mac that should sleep installs the rule, then turns SleepDisabled off, whoever turned it on;
  /// the one for lid-closed mode only installs it.
  @Test
  func thePasswordForSleepInstallsTheRuleThenTurnsSleepDisabledOff() throws {
    let forSleep = try #require(SleepRule.script(.installAndTurnOff, user: "artem", uid: 501, turnsOff: SleepRule.turnsOff(.installAndTurnOff, ownsSleepDisabled: false)))
    let lines = forSleep.split(separator: "\n")
    #expect(lines.suffix(2) == ["/bin/mv -f \"$t\" /private/etc/sudoers.d/vortex-stay-awake-501", "/usr/bin/pmset -a disablesleep 0"])
    let forLid = try #require(SleepRule.script(.install, user: "artem", uid: 501, turnsOff: SleepRule.turnsOff(.install, ownsSleepDisabled: true)))
    #expect(forLid.split(separator: "\n").last == "/bin/mv -f \"$t\" /private/etc/sudoers.d/vortex-stay-awake-501")
  }

  /// SleepDisabled goes through sudo without ever asking (`-n`), as exactly one of the rule's commands.
  @Test
  func sleepDisabledRunsTheRulesCommandsWithoutAsking() {
    #expect(SleepRule.sudoArguments(isDisabled: true) == ["-n", "/usr/bin/pmset", "-a", "disablesleep", "1"])
    #expect(SleepRule.sudoArguments(isDisabled: false) == ["-n", "/usr/bin/pmset", "-a", "disablesleep", "0"])
  }

  /// The script and the prompt's words go to osascript as the run handler's arguments, never into the AppleScript.
  @Test
  func theScriptAndThePromptNeverGoIntoTheAppleScript() {
    let script = "echo \"x\" 'y' $(z)"
    let prompt = "Vortex \"wants\" it"
    let arguments = SleepRule.adminArguments(script: script, prompt: prompt)
    #expect(Array(arguments.suffix(2)) == [script, prompt])
    let source = arguments.dropLast(2)
    #expect(!source.contains { $0.contains(script) || $0.contains(prompt) })
    #expect(source.contains { $0.contains("with administrator privileges") })
  }

  /// osascript says -128 when the user cancels the prompt; any other error is a failure.
  @Test
  func aCancelIsToldFromAFailure() {
    #expect(SleepRule.isCancel("0:120: execution error: User canceled. (-128)\n"))
    #expect(!SleepRule.isCancel("0:120: execution error: visudo: syntax error (1)\n"))
  }
}

/// SleepDisabled as Vortex turned it on: a record on disk while it is on, which the next launch reads, and the quit's
/// undo, which leaves the record when it fails.
struct OwnSleepDisabledTests {
  /// A record of its own in a temporary folder, as DataFolder's.
  func record() -> URL {
    FileManager.default.temporaryDirectory.appending(path: "vortex-sleep-\(UUID().uuidString)/sleep-disabled")
  }

  @Test
  func aRecordSaysVortexHasItOnUntilVortexTurnsItOff() {
    let url = record()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let own = OwnSleepDisabled(record: url, center: NotificationCenter()) { true }
    #expect(!own.isOn)
    own.set(true)
    #expect(own.isOn)
    // The next launch, another process, reads the same record.
    #expect(OwnSleepDisabled(record: url, center: NotificationCenter()) { true }.isOn)
    own.set(false)
    #expect(!own.isOn && !FileManager.default.fileExists(atPath: url.path))
  }

  /// A switch over a record in a temporary folder, `isOnNow` standing for macOS's SleepDisabled, which its `sudo` sets.
  func makeSwitch(_ url: URL, isOnNow: LockIsolated<Bool>, sudo: LockIsolated<[Bool]>) -> (SleepDisabledSwitch, OwnSleepDisabled) {
    let own = OwnSleepDisabled(record: url, center: NotificationCenter()) { true }
    let sleepDisabled = SleepDisabledSwitch(own: own, isOnNow: { isOnNow.value }) { isDisabled in
      sudo.withValue { $0.append(isDisabled) }
      isOnNow.setValue(isDisabled)
      return true
    }
    return (sleepDisabled, own)
  }

  /// Vortex's record names only what Vortex turned on: lid-closed mode over an outside SleepDisabled writes none, so the
  /// automatic undo of quit, launch and stop leaves it, while an explicit off, a click, turns it off whoever set it.
  /// Vortex's own the automatic undo turns off.
  @Test
  func theAutomaticUndoLeavesAnOutsideSleepDisabledAndAnExplicitOffTurnsItOff() async {
    let url = record()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let isOnNow = LockIsolated(true)
    let sudo = LockIsolated<[Bool]>([])
    let (sleepDisabled, own) = makeSwitch(url, isOnNow: isOnNow, sudo: sudo)
    #expect(await sleepDisabled.set(true))
    #expect(await !sleepDisabled.undoOwn())
    #expect(sudo.value.isEmpty && isOnNow.value && !own.isOn)
    #expect(await sleepDisabled.set(false))
    #expect(sudo.value == [false] && !isOnNow.value)

    #expect(await sleepDisabled.set(true))
    #expect(own.isOn && isOnNow.value)
    #expect(await !sleepDisabled.undoOwn())
    #expect(sudo.value == [false, true, false] && !isOnNow.value && !own.isOn)
  }

  /// A read that finds SleepDisabled off just after Vortex turned it on, before powerd applied it, leaves Vortex's
  /// record: the quit still turns it off. Only the automatic undo's own off-check clears it, finding it off.
  @Test
  func aStaleOffReadAfterVortexsOwnOnLeavesTheRecord() async {
    let url = record()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let isOnNow = LockIsolated(false)
    let own = OwnSleepDisabled(record: url, center: NotificationCenter()) { true }
    // `sudo` returns as soon as the setting is written; powerd applies it a moment later.
    let sleepDisabled = SleepDisabledSwitch(own: own, isOnNow: { isOnNow.value }) { _ in true }
    #expect(await sleepDisabled.set(true))
    #expect(!sleepDisabled.read() && own.isOn)
    isOnNow.setValue(true)
    #expect(sleepDisabled.read() && own.isOn)
    isOnNow.setValue(false)
    #expect(await !sleepDisabled.undoOwn())
    #expect(!own.isOn)
  }

  /// The quit turns it off only while Vortex has it on; a quit whose undo fails leaves the record for the next launch.
  @Test
  func theQuitTurnsItOffAndLeavesTheRecordWhenItFails() {
    let url = record()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let center = NotificationCenter()
    let turnedOff = LockIsolated(0)
    let works = LockIsolated(true)
    let own = OwnSleepDisabled(record: url, center: center) {
      turnedOff.withValue { $0 += 1 }
      return works.value
    }
    center.post(name: NSApplication.willTerminateNotification, object: nil)
    #expect(turnedOff.value == 0)
    own.set(true)
    own.set(true)
    center.post(name: NSApplication.willTerminateNotification, object: nil)
    #expect(turnedOff.value == 1 && !own.isOn)
    center.post(name: NSApplication.willTerminateNotification, object: nil)
    #expect(turnedOff.value == 1)
    works.setValue(false)
    own.set(true)
    center.post(name: NSApplication.willTerminateNotification, object: nil)
    #expect(turnedOff.value == 2 && own.isOn)
  }
}

/// SleepDisabled's changes as macOS's notification brings them: at each post a read at once and at 0.5 s and 2 s, and
/// only changes go out. The waits between reads are recorded and never slept, so nothing here depends on time.
struct SleepDisabledChangesTests {
  /// One post's reads of `values` in turn, from `start`: what goes out, and the waits asked for between the reads.
  func readAfterPost(_ values: [Bool], from start: Bool) async -> (emitted: [Bool], waits: [Duration]) {
    let next = LockIsolated(values)
    let waits = LockIsolated<[Duration]>([])
    var emitted: [Bool] = []
    await SleepDisabledChanges.readAfterPost(
      last: LockIsolated(start),
      wait: { delay in
        waits.withValue { $0.append(delay) }
        return true
      },
      read: { next.withValue { $0.removeFirst() } },
      emit: { emitted.append($0) }
    )
    return (emitted, waits.value)
  }

  /// A post is read at once, then 0.5 s after it and 2 s after it, as powerd applies the setting after the same post.
  @Test
  func aPostIsReadAtOnceThenAtHalfASecondAndAtTwoSeconds() async {
    #expect(await readAfterPost([false, false, false], from: false).waits == [.milliseconds(500), .milliseconds(1500)])
  }

  /// A change goes out once, whether it is applied as the post is heard or only at a later read; a post that changes
  /// nothing sends nothing.
  @Test
  func eachChangeGoesOutOnceWhenItIsAppliedAtOnceOrOnlyLater() async {
    #expect(await readAfterPost([true, true, true], from: false).emitted == [true])
    #expect(await readAfterPost([false, true, true], from: false).emitted == [true])
    #expect(await readAfterPost([false, false, true], from: false).emitted == [true])
    #expect(await readAfterPost([true, true, true], from: true).emitted.isEmpty)
  }

  /// The stream: each post's changes go out in order, read without waiting here; only an off after an on it saw clears
  /// Vortex's record.
  @Test
  func theStreamTellsEachPostsChangesAndAnOffAfterAnOnClearsTheRecord() async {
    let (posts, post) = AsyncStream.makeStream(of: Void.self)
    let values = LockIsolated([false, true, true, true, false, false])
    let offs = LockIsolated(0)
    let changes = SleepDisabledChanges.changes(
      posts: posts, start: false, wait: { _ in true }, sawOff: { offs.withValue { $0 += 1 } }
    ) { values.withValue { $0.isEmpty ? false : $0.removeFirst() } }
    var iterator = changes.makeAsyncIterator()
    post.yield()
    #expect(await iterator.next() == true)
    #expect(offs.value == 0)
    post.yield()
    #expect(await iterator.next() == false)
    #expect(offs.value == 1)
  }
}

#if DEBUG
  /// In the simulated clients' suite, which changes the simulation one test at a time.
  extension QAClientsTests {
    /// In a QA run `pmset`, `sudo` and the administrator's prompt never run: the prompt answers as the simulation says,
    /// and SleepDisabled works only with the rule in place.
    @Test
    func theAdministratorsPromptAnswersAsTheSimulationSays() async throws {
      defer {
        QASimulation.update {
          $0.sleepRule = QASimulation().sleepRule
          $0.sleepDisabled = QASimulation().sleepDisabled
          $0.ownSleepDisabled = QASimulation().ownSleepDisabled
          $0.adminPrompt = QASimulation().adminPrompt
        }
      }
      let system = SystemClient.qa
      try QASimulation.update { try $0.set(["sleepRule": "false", "adminPrompt": "cancel"]) }
      #expect(await system.setSleepRule(.install, "prompt") == .cancelled)
      #expect(!system.hasSleepRule())
      #expect(await !system.setSleepDisabled(true))
      try QASimulation.update { try $0.set(["adminPrompt": "allow"]) }
      #expect(await system.setSleepRule(.install, "prompt") == .done)
      #expect(system.hasSleepRule())
      #expect(await system.setSleepDisabled(true))
      #expect(system.isSleepDisabled() && QASimulation.current.value.ownSleepDisabled)
      // What Vortex left on goes off with the automatic undo.
      #expect(await !system.undoSleepDisabledLeftOn())
      #expect(!system.isSleepDisabled() && !QASimulation.current.value.ownSleepDisabled)
      // One set outside Vortex: the automatic undo and Remove permission leave it; the password for sleep turns it off.
      try QASimulation.update { try $0.set(["sleepDisabled": "true"]) }
      #expect(await !system.undoSleepDisabledLeftOn())
      #expect(await system.setSleepRule(.remove, "prompt") == .done)
      #expect(system.isSleepDisabled() && !system.hasSleepRule())
      #expect(await system.setSleepRule(.installAndTurnOff, "prompt") == .done)
      #expect(!system.isSleepDisabled() && system.hasSleepRule())
      try QASimulation.update { try $0.set(["adminPrompt": "fail"]) }
      #expect(await system.setSleepRule(.remove, "prompt") == .failed)
      #expect(system.hasSleepRule())
    }

    /// Resets what the record's tests change.
    func resetSleepDisabled() {
      QASimulation.update {
        let defaults = QASimulation()
        $0.sleepRule = defaults.sleepRule
        $0.sleepDisabled = defaults.sleepDisabled
        $0.ownSleepDisabled = defaults.ownSleepDisabled
      }
    }

    /// In a QA run, as live, an outside off the stream reports, after Vortex's own on, clears Vortex's record, so an
    /// outside on after it is left by the automatic undo (P4).
    @Test
    @MainActor
    func anOutsideOffTheStreamReportsClearsTheRecord() async throws {
      defer { resetSleepDisabled() }
      let system = SystemClient.qa
      try QASimulation.update { try $0.set(["sleepRule": "true", "sleepDisabled": "false"]) }
      #expect(await system.setSleepDisabled(true))
      var changes = system.sleepDisabledChanges().makeAsyncIterator()
      _ = try QASystem.shared.simulate(["set": "", "sleepDisabled": "false"])
      #expect(await changes.next() == false)
      #expect(!QASimulation.current.value.ownSleepDisabled)
      _ = try QASystem.shared.simulate(["set": "", "sleepDisabled": "true"])
      #expect(await changes.next() == true)
      #expect(await !system.undoSleepDisabledLeftOn())
      #expect(system.isSleepDisabled())
    }

    /// In a QA run, as live, a read alone leaves Vortex's record, even one that finds SleepDisabled off.
    @Test
    func aReadAloneLeavesTheRecord() async throws {
      defer { resetSleepDisabled() }
      let system = SystemClient.qa
      try QASimulation.update { try $0.set(["sleepRule": "true", "sleepDisabled": "false"]) }
      #expect(await system.setSleepDisabled(true))
      try QASimulation.update { try $0.set(["sleepDisabled": "false"]) }
      #expect(!system.isSleepDisabled() && QASimulation.current.value.ownSleepDisabled)
    }

    /// In a QA run SleepDisabled changes from outside Vortex only by `sim set sleepDisabled=`, told to whoever listens.
    @Test
    @MainActor
    func sleepDisabledChangesFromOutsideComeFromSimSet() async throws {
      defer { QASimulation.update { $0.sleepDisabled = QASimulation().sleepDisabled } }
      var changes = SystemClient.qa.sleepDisabledChanges().makeAsyncIterator()
      _ = try QASystem.shared.simulate(["set": "", "sleepDisabled": "true"])
      #expect(await changes.next() == true)
    }
  }

  /// In a QA run the reopen after System Settings' quit is logged and never run: no helper outlives the run.
  struct QASystemClientTests {
    @Test
    func theReopenIsLoggedNeverRun() {
      func count() -> Int {
        QALog.events.value.filter { $0.client == "system" && $0.event == "reopenAfterQuit" }.count
      }
      let before = count()
      SystemClient.qa.reopenAfterQuit()
      #expect(count() == before + 1)
    }
  }
#endif
