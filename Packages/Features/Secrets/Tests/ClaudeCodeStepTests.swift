import ComposableArchitecture
import Foundation
import SwiftUI
import Testing
import VortexCore
import VortexPlatform

@testable import FeatureSecrets

/// Connecting Claude Code, through a fake command client.
@MainActor
struct ClaudeCodeStepTests {
  static let token = "tok3n-0123456789abcdef"
  let runs = LockIsolated<[(command: String, environment: [String: String], timeout: Duration)]>([])
  let opened = LockIsolated<[URL]>([])

  /// The server listens and the token is ready; `answers` answer the look for `claude`, `mcp add` and `mcp get` in order, and
  /// there is no earlier entry for `mcp remove`.
  func makeStore(_ answers: [CommandClient.Output], server: SecretsFeature.ServerStatus = .listening(port: 47823)) -> TestStoreOf<SecretsFeature> {
    var state = SecretsFeature.State()
    state.server = server
    state.token = Self.token
    let answers = LockIsolated(answers)
    let store = TestStore(initialState: state) {
      SecretsFeature()
    } withDependencies: {
      $0.commandClient.run = { [runs] command, _, environment, timeout in
        runs.withValue { $0.append((command, environment, timeout)) }
        if command.contains("'mcp' 'remove'") { return CommandClient.Output(exitCode: 1) }
        return answers.withValue { $0.isEmpty ? CommandClient.Output(exitCode: 0) : $0.removeFirst() }
      }
      $0.fileClient.open = { [opened] url in opened.withValue { $0.append(url) } }
      // The live client over a shell and a disk of the test's own.
      $0.claudeCodeClient = .liveValue
      $0.fileClient.info = { [files] url in files.value[url.path] }
      $0.fileClient.contents = { _ in [] }
      $0.continuousClock = clock
    }
    store.exhaustivity = .off
    return store
  }

  let clock = TestClock()
  /// The files the fake disk holds, by path.
  let files = LockIsolated<[String: FileInfo]>([:])

  /// An executable `claude` at `path`.
  func installClaude(at path: String) {
    files.withValue { $0[path] = FileInfo(size: 1, isDirectory: false, isExecutable: true) }
  }

  /// What `pathCommand` prints in the user's shell: whatever a startup file printed first, then the marked PATH.
  static func shellPATH(_ path: String, printedBefore: String = "") -> CommandClient.Output {
    let marker = ClaudeFinder.pathMarker
    return CommandClient.Output(exitCode: 0, stdout: Data("\(printedBefore)\(marker)\n\(path)\n\(marker)\n".utf8))
  }

  /// 30 s on the clock end the step, however long the runs' own limits are: the shell's first start counts too.
  @Test
  func thirtySecondsOnTheClockEndConnectAsAFailureAndStopTheLook() async {
    let stopped = LockIsolated(false)
    let store = makeStore([])
    store.dependencies.commandClient.run = { [stopped] _, _, _, _ in
      // A shell that never tells its PATH: only cancelling stops it, as CommandClient then stops what it started.
      do {
        try await Task.sleep(for: .seconds(3600))
      } catch {
        stopped.setValue(true)
        throw error
      }
      return CommandClient.Output(exitCode: 0)
    }
    await store.send(.connectTapped) { $0.connect = .running }
    await clock.advance(by: .seconds(29))
    #expect(store.state.connect == .running)
    await clock.advance(by: .seconds(1))
    await store.receive(\.connectTimeLimitReached) { $0.connect = .failed(exitCode: 143) }
    for _ in 0..<100 where !stopped.value {
      try? await Task.sleep(for: .milliseconds(5))
    }
    #expect(stopped.value)
    #expect(!store.state.settings.addedToClaudeCode)
  }

  /// What `claude` is just at then goes on: it writes into its own files. Nothing more begins, and no more is heard of it.
  @Test
  func whatClaudeIsAtIsNeverCutShort() async {
    installClaude(at: "/opt/homebrew/bin/claude")
    let store = makeStore([]), path = Self.shellPATH("/opt/homebrew/bin")
    let (works, ends) = AsyncStream.makeStream(of: Never.self)
    let wasCut = LockIsolated<Bool?>(nil)
    store.dependencies.commandClient.run = { [runs, wasCut] command, _, environment, timeout in
      runs.withValue { $0.append((command, environment, timeout)) }
      guard command != ClaudeFinder.pathCommand else { return path }
      await Task { for await _ in works {} }.value
      wasCut.setValue(Task.isCancelled)
      return CommandClient.Output(exitCode: 0)
    }
    await store.send(.connectTapped)
    while runs.value.count < 2 { await Task.yield() }
    await clock.advance(by: SecretsFeature.connectLimit)
    await store.receive(\.connectTimeLimitReached) { $0.connect = .failed(exitCode: 143) }
    ends.finish()
    await store.finish()
    #expect(wasCut.value == false && runs.value.count == 2)
    #expect(store.state.connect == .failed(exitCode: 143) && !store.state.settings.addedToClaudeCode)
  }

  /// A run that ends in time stops the limit: nothing changes 30 s later.
  @Test
  func aConnectThatEndsInTimeIsNotFailedLater() async {
    installClaude(at: "/opt/homebrew/bin/claude")
    let store = makeStore([Self.shellPATH("/usr/bin:/bin:/opt/homebrew/bin"), CommandClient.Output(exitCode: 0)])
    await store.send(.connectTapped)
    await store.receive(\.connectFinished) { $0.connect = .added }
    await clock.advance(by: .seconds(31))
    #expect(store.state.connect == .added)
  }

  /// A greeting before the PATH changes nothing: Vortex runs the executable it found on the PATH, by its absolute
  /// path, never a line of output.
  @Test
  func noiseBeforeThePathIsNeverRun() async {
    installClaude(at: "/opt/homebrew/bin/claude")
    let check = Self.shellPATH("/usr/bin:/opt/homebrew/bin", printedBefore: "Welcome back\nalias claude=/tmp/evil\n/tmp/evil\n")
    let store = makeStore([check, CommandClient.Output(exitCode: 0)])
    await store.send(.connectTapped)
    await store.receive(\.connectFinished) { $0.connect = .added }
    #expect(runs.value.count == 3)
    #expect(runs.value.dropFirst().allSatisfy { $0.command.hasPrefix("'/opt/homebrew/bin/claude' 'mcp' ") })
    #expect(runs.value.allSatisfy { !$0.command.contains("evil") && !$0.command.contains("Welcome") })
  }

  /// A `claude` that isn't an executable file is skipped; with none left, Claude Code isn't installed and nothing runs.
  @Test
  func aClaudeThatIsNotAnExecutableFileIsNotInstalled() async {
    files.withValue {
      $0["/usr/bin/claude"] = FileInfo(size: 1, isDirectory: false, isExecutable: false)
      $0["/opt/homebrew/bin/claude"] = FileInfo(size: nil, isDirectory: true, isExecutable: false)
    }
    let store = makeStore([Self.shellPATH("/usr/bin:/opt/homebrew/bin")])
    await store.send(.connectTapped)
    await store.receive(\.connectFinished) { $0.connect = .notInstalled }
    #expect(runs.value.count == 1)
  }

  /// `claude` that only .zshrc puts on the PATH, or reaches by an alias, is found at the places its installers use,
  /// and run by its path, quoted as one word.
  @Test
  func claudeOutsideTheShellsPathIsFoundWhereItsInstallersPutIt() async {
    let local = URL.homeDirectory.appending(path: ".claude/local/claude").path
    installClaude(at: local)
    let store = makeStore([Self.shellPATH("/usr/bin:/bin"), CommandClient.Output(exitCode: 0)])
    await store.send(.connectTapped)
    await store.receive(\.connectFinished) { $0.connect = .added }
    #expect(runs.value.count == 3)
    #expect(runs.value.dropFirst().allSatisfy { $0.command.hasPrefix("\(ClaudeFinder.shellQuoted(local)) 'mcp' ") })
  }

  /// A check that prints no marked PATH still looks at the installers' places; with nothing there, not installed.
  @Test
  func aCheckThatPrintsNoPathIsNotInstalled() async {
    let store = makeStore([CommandClient.Output(exitCode: 0)])
    await store.send(.connectTapped)
    await store.receive(\.connectFinished) { $0.connect = .notInstalled }
    #expect(runs.value.count == 1)
  }

  var isStepDone: Bool {
    @Shared(.onboardingStepsDone) var done
    return done.contains(SecretsFeature.id)
  }

  @Test
  func connectChecksForClaudeThenAddsVortexWithTheTokenOnlyInTheEnvironment() async {
    installClaude(at: "/opt/homebrew/bin/claude")
    let store = makeStore([Self.shellPATH("/usr/bin:/opt/homebrew/bin"), CommandClient.Output(exitCode: 0)])
    await store.send(.connectTapped) { $0.connect = .running }
    await store.receive(\.connectFinished) { $0.connect = .added }
    #expect(runs.value.count == 3)
    #expect(runs.value[0].command == ClaudeFinder.pathCommand)
    #expect(runs.value[1].command == "'/opt/homebrew/bin/claude' 'mcp' 'remove' '--scope' 'user' 'vortex'")
    #expect(runs.value[2].command.hasPrefix("'/opt/homebrew/bin/claude' 'mcp' 'add' '--transport' 'http' '--scope' 'user' 'vortex' 'http://127.0.0.1:47823/mcp' "))
    // The token is in that one's environment only: never in a command, which logs and QA show.
    #expect(runs.value.allSatisfy { !$0.command.contains(Self.token) })
    #expect(runs.value.map { $0.environment[ClaudeCommand.tokenVariable] } == [nil, nil, Self.token])
    #expect(store.state.settings.addedToClaudeCode)
    #expect(isStepDone)
  }

  @Test
  func withoutClaudeItSaysClaudeCodeIsNotInstalledAndRunsNothingElse() async {
    let store = makeStore([CommandClient.Output(exitCode: 1)])
    await store.send(.connectTapped)
    await store.receive(\.connectFinished) { $0.connect = .notInstalled }
    #expect(runs.value.count == 1)
    #expect(!isStepDone)
    #expect(!store.state.settings.addedToClaudeCode)
    await store.send(.getClaudeCodeTapped).finish()
    #expect(opened.value == [SecretsFeature.claudeCodeURL])
  }

  /// A failure keeps only the exit code: what the shell printed, the token included, never shows.
  @Test
  func aFailureKeepsOnlyTheExitCodeNeverTheOutput() async {
    let leaked = CommandClient.Output(exitCode: 1, stdout: Data("Bearer \(Self.token)".utf8), stderr: Data("bad \(Self.token)".utf8))
    installClaude(at: "/opt/homebrew/bin/claude")
    let store = makeStore([Self.shellPATH("/usr/bin:/opt/homebrew/bin"), leaked])
    await store.send(.connectTapped)
    await store.receive(\.connectFinished) { $0.connect = .failed(exitCode: 1) }
    #expect(!String(describing: store.state.connect).contains(Self.token))
    #expect(!isStepDone)
  }

  /// Its own time limit ends as any other failure.
  @Test
  func aCommandThatHadToBeStoppedIsAFailure() async {
    installClaude(at: "/opt/homebrew/bin/claude")
    let store = makeStore([Self.shellPATH("/usr/bin:/opt/homebrew/bin"), CommandClient.Output(exitCode: 143, timedOut: true)])
    await store.send(.connectTapped)
    await store.receive(\.connectFinished) { $0.connect = .failed(exitCode: 143) }
    #expect(!isStepDone)
  }

  /// With the server down, the step shows the Keys card's message, which names the port and says what to do, never
  /// Settings' status line; Connect is hidden and Skip stays.
  @Test
  func withTheServerDownTheStepShowsTheKeysCardsMessageWithThePort() {
    var state = SecretsFeature.State()
    state.$settings.withLock { $0.port = 55555 }
    state.token = Self.token
    for failure in [MCPFailure.portTaken, .other] {
      state.server = .failed(failure)
      #expect(state.claudeStepBody == .serverFailure(.listen(port: 55555, failure)))
      #expect(state.serverFailure == .listen(port: 55555, failure))
      #expect(!state.canConnect)
      #expect(!state.isClaudeStepDone)
    }
    for server in [SecretsFeature.ServerStatus.off, .starting, .listening(port: 55555)] {
      state.server = server
      #expect(state.claudeStepBody == .connect)
      #expect(state.serverFailure == nil)
    }
  }

  /// Without the token the step names the keychain, not a port: another port wouldn't help.
  @Test
  func withoutTheTokenTheStepShowsTheKeychainsMessage() {
    var state = SecretsFeature.State()
    state.server = .tokenUnavailable
    #expect(state.claudeStepBody == .serverFailure(.token))
    #expect(state.serverFailure == .token)
    #expect(state.server.isFailed)
    #expect(!state.canConnect)
  }

  /// Under the page's buttons 137 pt are left in the catalog's window: whatever came of it stands there whole.
  @Test
  func everyAnswerFitsOnTheFeaturesPage() {
    for connect in [SecretsFeature.ConnectStatus.idle, .added, .notInstalled, .failed(exitCode: 143)] {
      var state = SecretsFeature.State()
      state.server = .listening(port: 47823)
      state.token = Self.token
      state.connect = connect
      state.$settings.withLock { $0.addedToClaudeCode = connect == .added }
      let view = ClaudeCodeStepView(store: Store(initialState: state) { SecretsFeature() }).frame(width: 366)
      let height = NSHostingView(rootView: view).fittingSize.height
      #expect(height <= 130, "\(connect): \(height)")
    }
  }

  /// Connected, the settings say so and no longer how to connect. Another port is new to Claude Code: it is connected anew.
  @Test
  func theSettingsSayWhetherItIsConnected() async {
    let store = makeStore([]), connected = Text("Connected ✓", bundle: .module)
    func status() -> Text { SecretsSettingsView(store: Store(initialState: store.state) { SecretsFeature() }).status }
    #expect(status() != connected)
    await store.send(.server(.sessionStarted(MCPSession(id: "s1", client: "Claude Code"))))
    #expect(status() == connected)
    store.state.$settings.withLock { $0.addedToClaudeCode = true }
    await store.send(.portChanged(50_123))
    await store.send(.server(.listening(port: 50_123)))
    #expect(status() != connected && !isStepDone && store.state.settings.port == 50_123)
  }

  // MARK: Leaving Claude Code

  /// `claude` finds or adds the server, and holds each command that contains `slow` until `ends` finishes; the commands
  /// without the path, in order, each marked if it was cut short.
  private func claude(slow: String, until ends: AsyncStream<Never>) -> (TestStoreOf<SecretsFeature>, LockIsolated<[String]>) {
    installClaude(at: "/opt/homebrew/bin/claude")
    let store = makeStore([]), path = Self.shellPATH("/opt/homebrew/bin")
    let done = LockIsolated<[String]>([]), hasServer = LockIsolated(false)
    store.dependencies.commandClient.run = { command, _, _, _ in
      guard command != ClaudeFinder.pathCommand else { return path }
      let name = ["add", "get", "remove"].first { command.contains("'mcp' '\($0)'") } ?? command
      done.withValue { $0.append(name) }
      if name == slow { await Task { for await _ in ends {} }.value }
      if Task.isCancelled { done.withValue { $0.append("\(name) cut short") } }
      if name != "get" { hasServer.setValue(name == "add") }
      return CommandClient.Output(exitCode: hasServer.value ? 0 : 1)
    }
    return (store, done)
  }

  /// Removed, Keys leave Claude Code nothing that would fail in every chat, whatever they last knew of it: the person may
  /// have run the command by hand.
  @Test(arguments: [true, false])
  func removedKeysLeaveClaudeCode(wereConnected: Bool) async {
    let (store, done) = claude(slow: "", until: .finished)
    store.state.$settings.withLock { ($0.addedToClaudeCode, $0.hasConnected) = (wereConnected, wereConnected) }
    await store.send(.stop).finish()
    #expect(done.value == ["remove", "get"])
    #expect(!store.state.settings.addedToClaudeCode && !store.state.settings.hasConnected && !isStepDone && store.state.leftovers.isEmpty)
  }

  /// What couldn't be taken out stands on the page with its command, until Keys start again.
  @Test
  func whatStaysInClaudeCodeIsSaid() async {
    installClaude(at: "/opt/homebrew/bin/claude")
    // `mcp get` finds it still, or doesn't answer.
    for look in [CommandClient.Output(exitCode: 0), .init(exitCode: 143, timedOut: true)] {
      let store = makeStore([Self.shellPATH("/opt/homebrew/bin"), look])
      await store.send(.stop)
      await store.receive(\.staysInClaudeCode)
      #expect(store.state.leftovers[SecretsFeature.id]?.command == "claude mcp remove --scope user vortex")
      store.state.$leftovers.withLock { $0 = [:] }
    }
    // Nobody to leave.
    files.setValue([:])
    await makeStore([Self.shellPATH("/opt/homebrew/bin")]).send(.stop).finish()
    @Shared(.leftovers) var leftovers
    #expect(leftovers.isEmpty)
  }

  /// Removed right after they were added, while that still connects them: `claude` ends what it is at, and Keys go after it.
  @Test
  func removedWhileTheyConnectKeysLeaveToo() async {
    let (adds, isAdded) = AsyncStream.makeStream(of: Never.self)
    let (store, done) = claude(slow: "add", until: adds)
    await store.send(.connectTapped)
    while done.value.last != "add" { await Task.yield() }
    let leaving = await store.send(.stop) { $0.connect = .idle }
    for _ in 0..<1000 { await Task.yield() }
    #expect(done.value == ["remove", "add"])
    isAdded.finish()
    await leaving.finish()
    #expect(done.value == ["remove", "add", "remove", "get"])
    #expect(!store.state.settings.addedToClaudeCode && !isStepDone && store.state.leftovers.isEmpty)
    await store.finish()
  }

  /// Undo comes while they are still being taken out: they are back in the end, and nothing says that they stayed.
  @Test
  func undoneWhileTheyLeaveKeysAreConnectedAgain() async {
    let (removes, isRemoved) = AsyncStream.makeStream(of: Never.self)
    let (store, done) = claude(slow: "remove", until: removes)
    store.state.$settings.withLock { $0.addedToClaudeCode = true }
    await store.send(.stop)
    while done.value.isEmpty { await Task.yield() }
    await store.send(.server(.listening(port: 47823)))
    await store.send(.connectTapped)
    for _ in 0..<1000 { await Task.yield() }
    #expect(done.value == ["remove"])
    isRemoved.finish()
    await store.receive(\.connectFinished) { $0.connect = .added }
    #expect(done.value == ["remove", "remove", "add"])
    #expect(store.state.settings.addedToClaudeCode && isStepDone && store.state.leftovers.isEmpty)
    await store.finish()
  }

  @Test
  func connectWaitsForTheServerToListen() async {
    for server in [SecretsFeature.ServerStatus.starting, .off, .failed(.portTaken), .tokenUnavailable] {
      let store = makeStore([], server: server)
      #expect(!store.state.canConnect)
      await store.send(.connectTapped).finish()
    }
    #expect(runs.value.isEmpty)
  }

  /// Just added, Keys are connected by themselves: that waits for the server, which has only begun to start, and hears once
  /// it is over how it ended.
  @Test
  func justAddedItWaitsForTheServerAndHearsHowItEnded() async {
    func click(_ server: SecretsFeature.ServerStatus, _ result: CommandClient.Output? = nil) async -> String? {
      let test = makeStore([Self.shellPATH("/usr/bin")] + [result].compactMap(\.self), server: .starting)
      let store = Store(initialState: test.state) { SecretsFeature() } withDependencies: { $0 = test.dependencies }
      async let problem = store.connect()
      for _ in 0..<20 { await Task.yield() }
      #expect(runs.value.isEmpty)
      switch server {
      case let .listening(port): store.send(.server(.listening(port: port)))
      case let .failed(failure): store.send(.server(.failed(failure)))
      default: store.send(.tokenFailed)
      }
      let end = await problem
      runs.setValue([])
      return end
    }
    #expect(await click(.listening(port: 47823)) != nil)
    installClaude(at: "/usr/bin/claude")
    #expect(await click(.listening(port: 47823), .init(exitCode: 7))?.contains("7") == true)
    #expect(await click(.failed(.portTaken)) != nil)
    #expect(await click(.tokenUnavailable) != nil && !isStepDone)
    #expect(await click(.listening(port: 47823), .init(exitCode: 0)) == nil && isStepDone)
  }

  /// Done also when Claude Code connected before, or connects now.
  @Test
  func theStepIsDoneOnceClaudeCodeConnects() async {
    let store = makeStore([])
    #expect(!isStepDone)
    await store.send(.server(.sessionStarted(MCPSession(id: "s1", client: "Claude Code"))))
    #expect(isStepDone)
  }
}

extension SecretsFeatureTests {
  /// Done at start when Claude Code connected in an earlier launch.
  @Test
  func theClaudeCodeStepIsDoneAtStartAfterAnEarlierConnection() async {
    @Shared(.secretsSettings) var settings
    $settings.withLock { $0.hasConnected = true }
    let store = makeStore()
    await store.send(.start)
    await store.receive(\.loaded)
    @Shared(.onboardingStepsDone) var done
    #expect(done.contains(SecretsFeature.id))
    await store.send(.stop)
  }
}
