import ComposableArchitecture
import Darwin
import Foundation
import Testing

@testable import VortexPlatform

/// The live client over a shell and a disk of the test's own.
struct ClaudeCodeClientTests {
  /// A copy that the Claude app keeps for itself.
  static func app(_ version: String) -> String {
    "~/Library/Application Support/Claude/claude-code/\(version)/0a1b/claude.app/Contents/MacOS/claude"
  }

  /// What `copies` finds when the shell's PATH is `path` and `programs` are on the disk; `~` is the home folder.
  func copies(path: String = "/usr/bin:/bin", _ programs: String...) async -> [String] {
    let home = URL.homeDirectory.path
    let programs = programs.map { $0.replacingOccurrences(of: "~", with: home) }
    return await withDependencies {
      $0.commandClient.run = { command, _, _, _ in
        #expect(command == ClaudeFinder.pathCommand)
        let marker = ClaudeFinder.pathMarker
        return CommandClient.Output(exitCode: 0, stdout: Data("\(marker)\n\(path)\n\(marker)\n".utf8))
      }
      $0.fileClient.info = { file in
        programs.contains(file.path) ? FileInfo(size: 1, isDirectory: false, isExecutable: true) : nil
      }
      $0.fileClient.contents = { folder in
        let inside = programs.filter { $0.hasPrefix(folder.path + "/") }
        return Set(inside.map { $0.dropFirst(folder.path.count + 1).prefix { $0 != "/" } }).map { folder.appending(path: $0) }
      }
    } operation: {
      await ClaudeCodeClient.liveValue.copies().map { $0.path.replacingOccurrences(of: home, with: "~") }
    }
  }

  @Test
  func theUsersOwnCommandComesFirst() async {
    #expect(await copies(path: "/opt/tools", Self.app("2.1.355"), "/opt/tools/claude") == ["/opt/tools/claude", Self.app("2.1.355")])
    // Found where its installer puts it too, as Keys finds it.
    #expect(await copies("~/.local/bin/claude") == ["~/.local/bin/claude"])
  }

  @Test
  func withoutItTheNewestCopyInsideTheApp() async {
    #expect(await copies(Self.app("2.1.354"), Self.app("2.1.355")) == [Self.app("2.1.355")])
    #expect(await copies(Self.app("2.1.355"), Self.app("2.1.1000"), Self.app("2.1.354")) == [Self.app("2.1.1000")])
    #expect(await copies() == [])
  }

  /// Runs `command` with a shell that answers `output`; what the shell was given, and what came of it.
  func run(_ command: ClaudeCommand, answering output: CommandClient.Output = .init(exitCode: 0)) async -> (
    given: (command: String, folder: URL?, environment: [String: String], timeout: Duration)?, output: CommandClient.Output?
  ) {
    let given = LockIsolated<(String, URL?, [String: String], Duration)?>(nil)
    let result = await withDependencies {
      $0.commandClient.run = { command, folder, environment, timeout in
        given.setValue((command, folder, environment, timeout))
        return output
      }
    } operation: {
      await ClaudeCodeClient.liveValue.run(URL(fileURLWithPath: "/Users/it's me/$HOME/claude"), command)
    }
    return (given.value, result)
  }

  @Test
  func onlyTheseSevenCommandsAndEveryWordQuoted() async {
    let me = #"'/Users/it'\''s me/$HOME"#
    let commands: [(ClaudeCommand, String)] = [
      (.version, "'--version'"),
      (.chats, "'agents' '--json'"),
      (.plugins, "'plugin' 'list' '--json'"),
      (.marketplaces, "'plugin' 'marketplace' 'list' '--json'"),
      (.addMarketplace(URL(fileURLWithPath: "/Users/it's me/$HOME")), "'plugin' 'marketplace' 'add' \(me)'"),
      (.install(plugin: "a@b"), "'plugin' 'install' 'a@b'"),
      (.removeMarketplace("b"), "'plugin' 'marketplace' 'remove' 'b'"),
    ]
    for (command, words) in commands {
      #expect(await run(command).given?.command == "\(me)/claude' \(words)")
    }
  }

  @Test
  func itStaysOffTheNetworkAsFarAsItCan() async {
    let given = await run(.plugins).given
    #expect(given?.environment == ["CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC": "1", "DISABLE_AUTOUPDATER": "1"])
    #expect(given?.folder == nil)
    #expect(given?.timeout == .seconds(20))
  }

  /// A failure is an answer, with its words; a command that had to be stopped is none.
  @Test
  func onlyACommandThatEndedAnswers() async {
    let failure = CommandClient.Output(exitCode: 1, stderr: Data("blocked by enterprise policy".utf8))
    #expect(await run(.plugins, answering: failure).output == failure)
    #expect(await run(.plugins, answering: .init(exitCode: 143, timedOut: true)).output == nil)
  }

  @Test
  func aProcessThatIsGoneEndsAtOnce() async {
    let claude = ClaudeCodeClient.liveValue
    // macOS counts its processes up to 99,998.
    #expect(claude.program(100_000) == nil)
    await claude.ended(100_000)
    // One that lives is waited for until nobody wants to know.
    #expect(claude.program(getpid())?.lastPathComponent == ProcessInfo.processInfo.arguments[0].split(separator: "/").last.map(String.init))
    let waiting = Task { await claude.ended(getpid()) }
    waiting.cancel()
    await waiting.value
  }
}

#if DEBUG
  /// In the simulated clients' suite, which changes the simulation one test at a time.
  extension QAClientsTests {
    /// In a QA run Claude Code is where `sim set` says, `sim shell` answers for it, and a chat that `sim call` says is the
    /// Claude app's runs from the app's folder.
    @Test
    @MainActor
    func claudeCodeIsWhereTheSimulationSays() async throws {
      defer { QASimulation.update { ($0.claude, $0.commandRules) = ("command", []) } }
      let claude = ClaudeCodeClient.qa
      let command = try #require(await claude.copies().first)
      #expect(command.path == "/opt/homebrew/bin/claude")
      _ = try QASystem.shared.simulate(["shell": "", "match": "--version", "exit": "0", "stdout": "2.1.355 (Claude Code)"])
      await withDependencies {
        $0.commandClient = .qa
      } operation: {
        #expect(await claude.run(command, .version) == CommandClient.Output(exitCode: 0, stdout: Data("2.1.355 (Claude Code)".utf8)))
      }
      _ = try QASystem.shared.simulate(["set": "", "claude": "app"])
      #expect(await claude.copies().map { $0.path.hasPrefix(ClaudeFinder.appFolder.path + "/claude-code/") } == [true])
      _ = try QASystem.shared.simulate(["set": "", "claude": "none"])
      #expect(await claude.copies() == [])
      #expect(throws: QAError.self) { try QASystem.shared.simulate(["set": "", "claude": "everywhere"]) }

      let calls = try LocalSocketClient.qa.calls(URL(fileURLWithPath: "/s"))
      _ = try QASystem.shared.simulate(["call": "", "path": "/hook", "pid": "71", "entry": "claude-desktop"])
      _ = try QASystem.shared.simulate(["call": "", "path": "/hook", "pid": "72", "entry": "cli"])
      #expect(claude.program(71)?.path.hasPrefix(ClaudeFinder.appFolder.path + "/") == true)
      #expect(claude.program(72) == nil)
      _ = calls
      // The processes are made up, so none of them ever ends.
      let waiting = Task { await claude.ended(71) }
      waiting.cancel()
      await waiting.value
    }
  }
#endif
