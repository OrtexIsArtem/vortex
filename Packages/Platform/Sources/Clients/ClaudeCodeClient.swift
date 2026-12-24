import ComposableArchitecture
import Darwin
import Foundation

/// Claude Code on this Mac: where its `claude` command is, the few things Vortex asks of it, and the processes its chats run
/// in.
@DependencyClient
public struct ClaudeCodeClient: Sendable {
  /// The user's own `claude`, found as Keys finds it, then the newest copy that the Claude app keeps for itself; without
  /// those that aren't there.
  public var copies: @Sendable () async -> [URL] = { [] }
  /// Runs `command` in the home folder, for 20 s at most. Nil when it couldn't run or had to be stopped. One that changes
  /// Claude Code's own files waits its turn, and once begun runs to its end, whoever still waits for that.
  public var run: @Sendable (_ claude: URL, _ command: ClaudeCommand) async -> CommandClient.Output?
  /// The program a process runs; nil when there is no such process, or it is another user's.
  public var program: @Sendable (_ pid: Int32) -> URL? = { _ in nil }
  /// Returns as the process ends, at once when there is none.
  public var ended: @Sendable (_ pid: Int32) async -> Void
}

/// All that Vortex ever runs of Claude Code.
public enum ClaudeCommand: Equatable, Sendable, CustomStringConvertible {
  case version
  /// The chats that are open now.
  case chats
  case plugins
  /// Where its plugins come from.
  case marketplaces
  case addMarketplace(URL)
  case install(plugin: String)
  case removeMarketplace(String)
  /// Exit code 0 only while `claude` knows an MCP server of this name.
  case server(String)
  /// An MCP server for every project. A name that `claude` has it refuses.
  case addServer(String, at: String, token: String)
  case removeServer(String)

  /// The environment variable that holds a server's token, and nothing else does.
  public static let tokenVariable = "VORTEX_MCP_TOKEN"

  /// Never the token.
  public var description: String { words.joined(separator: " ") }

  var words: [String] {
    switch self {
    case .version: ["--version"]
    case .chats: ["agents", "--json"]
    case .plugins: ["plugin", "list", "--json"]
    case .marketplaces: ["plugin", "marketplace", "list", "--json"]
    case let .addMarketplace(folder): ["plugin", "marketplace", "add", folder.path]
    case let .install(plugin): ["plugin", "install", plugin]
    case let .removeMarketplace(name): ["plugin", "marketplace", "remove", name]
    case let .server(name): ["mcp", "get", name]
    case let .addServer(name, address, _): ["mcp", "add", "--transport", "http", "--scope", "user", name, address]
    case let .removeServer(name): ["mcp", "remove", "--scope", "user", name]
    }
  }

  /// As the shell gets it: every word quoted, but for the one that it takes from the environment.
  func line(_ claude: URL) -> String {
    let line = ([claude.path] + words).map(ClaudeFinder.shellQuoted).joined(separator: " ")
    // What these two print may hold the token.
    return switch self {
    case .addServer: line + " --header \"Authorization: Bearer $\(Self.tokenVariable)\" >/dev/null 2>&1"
    case .server: line + " >/dev/null 2>&1"
    default: line
    }
  }

  var environment: [String: String] {
    // Nothing here needs the network, so `claude` leaves it alone: no reports, no update of itself.
    var environment = ["CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC": "1", "DISABLE_AUTOUPDATER": "1"]
    if case let .addServer(_, _, token) = self { environment[Self.tokenVariable] = token }
    return environment
  }

  /// Whether it changes Claude Code's own files.
  var isChange: Bool {
    switch self {
    case .version, .chats, .plugins, .marketplaces, .server: false
    case .addMarketplace, .install, .removeMarketplace, .addServer, .removeServer: true
    }
  }
}

/// Those that change Claude Code's own files go one after another, whichever feature asks. Older ones (2.1.220) don't lock
/// them: of two at once one's change can be lost, though both say that it worked.
private final class Turns: DependencyKey, Sendable {
  static let liveValue = Turns()
  static var testValue: Turns { Turns() }

  private let last = LockIsolated<Task<Void, Never>?>(nil)

  func take<Value: Sendable>(_ work: @escaping @Sendable () async -> Value) async -> Value {
    await last.withValue { last in
      let turn = Task { [last] in
        await last?.value
        return await work()
      }
      last = Task { _ = await turn.value }
      return turn
    }.value
  }
}

extension ClaudeCodeClient: DependencyKey {
  public static let liveValue = ClaudeCodeClient(
    copies: {
      @Dependency(\.commandClient) var commands
      let answer = try? await commands.run(ClaudeFinder.pathCommand, nil, [:], .seconds(5))
      let path = answer.flatMap { ClaudeFinder.markedPath(String(decoding: $0.stdout, as: UTF8.self)) } ?? ""
      return [await ClaudeFinder.usersClaude(path: path), await ClaudeFinder.appsClaude()].compactMap(\.self)
    },
    run: { claude, command in
      @Dependency(\.commandClient) var commands
      @Dependency(Turns.self) var turns
      let run = { @Sendable () async -> CommandClient.Output? in
        let output = try? await commands.run(command.line(claude), nil, command.environment, .seconds(20))
        return output?.timedOut == true ? nil : output
      }
      // Who has given up by now begins nothing more.
      guard !Task.isCancelled else { return nil }
      return command.isChange ? await turns.take(run) : await run()
    },
    program: { pid in
      var path = [UInt8](repeating: 0, count: 4 * Int(MAXPATHLEN))
      let length = proc_pidpath(pid, &path, UInt32(path.count))
      return length > 0 ? URL(fileURLWithPath: String(decoding: path.prefix(Int(length)), as: UTF8.self)) : nil
    },
    ended: { pid in
      let (ended, end) = AsyncStream.makeStream(of: Never.self)
      let process = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: .global())
      process.setEventHandler { end.finish() }
      process.activate()
      for await _ in ended {}
      process.cancel()
    }
  )

  public static let testValue = ClaudeCodeClient()
}

extension DependencyValues {
  public var claudeCodeClient: ClaudeCodeClient {
    get { self[ClaudeCodeClient.self] }
    set { self[ClaudeCodeClient.self] = newValue }
  }
}

/// Where `claude` is, for Keys and for `ClaudeCodeClient`.
public enum ClaudeFinder {
  /// The line around the PATH in the check's output: whatever a startup file prints comes before it and is never read.
  public static let pathMarker = "__vortex_claude_path__"
  /// Asks the user's login shell, with the terminal's environment, for its PATH only: plain commands that zsh, bash and
  /// fish run alike (`printenv` is a program, not shell syntax). Vortex looks for `claude` itself (`claudeCandidates`).
  public static var pathCommand: String {
    "echo \(pathMarker); printenv PATH; echo \(pathMarker)"
  }

  /// The PATH between the two markers of `pathCommand`'s output; nil unless both markers stand on lines of their own
  /// with at most one line between them. An unset PATH reads as empty.
  public static func markedPath(_ output: String) -> String? {
    // Any line end: "\r\n" is one Character in Swift, and `isNewline` counts it.
    let lines = output.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
    guard let start = lines.firstIndex(of: pathMarker),
          let end = lines[(start + 1)...].firstIndex(of: pathMarker),
          end - start <= 2
    else { return nil }
    return end - start == 2 ? lines[start + 1] : ""
  }

  /// Where to look for `claude`, in order: each absolute directory on the PATH, then the places Claude Code's
  /// installers use (code.claude.com's install docs), which a non-interactive shell may lack: the native installer's
  /// ~/.local/bin, often put on the PATH only in .zshrc; the old local install, which .zshrc reaches by an alias;
  /// Homebrew. Every candidate is an absolute path to a file named `claude`.
  public static func claudeCandidates(path: String, home: URL) -> [URL] {
    let onPath = path.split(separator: ":").map(String.init).filter { $0.hasPrefix("/") }
    let installers = [
      home.appending(path: ".local/bin").path, home.appending(path: ".claude/local").path, "/opt/homebrew/bin", "/usr/local/bin",
    ]
    var seen = Set<String>()
    return (onPath + installers)
      .map { URL(fileURLWithPath: $0, isDirectory: true).standardizedFileURL.appending(path: "claude") }
      .filter { seen.insert($0.path).inserted }
  }

  /// `text` as one word for the shell, whatever it holds.
  public static func shellQuoted(_ text: String) -> String {
    "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'"
  }

  /// The first of `claudeCandidates` that is an existing file this user may run: always an absolute path to a file
  /// named `claude`, checked here before anything runs it. Nil: the user has no such command.
  public static func usersClaude(path: String) async -> URL? {
    for candidate in claudeCandidates(path: path, home: URL.homeDirectory) where await isProgram(candidate) { return candidate }
    return nil
  }

  /// The Claude app's bundle id.
  public static let appID = "com.anthropic.claudefordesktop"

  /// The Claude app's own folder. The programs of its chats lie in it too, not only the copies `appsClaude` looks at.
  public static let appFolder = URL.homeDirectory.appending(path: "Library/Application Support/Claude")

  /// The newest copy of Claude Code in the app's folder: claude-code/<version>/<build>/claude.app/Contents/MacOS/claude.
  static func appsClaude() async -> URL? {
    @Dependency(\.fileClient) var files
    let versions = await files.contents(appFolder.appending(path: "claude-code"))
    for version in versions.sorted(by: { AppVersion.isNewer($0.lastPathComponent, than: $1.lastPathComponent) }) {
      for build in await files.contents(version) {
        let claude = build.appending(path: "claude.app/Contents/MacOS/claude")
        if await isProgram(claude) { return claude }
      }
    }
    return nil
  }

  private static func isProgram(_ file: URL) async -> Bool {
    @Dependency(\.fileClient) var files
    guard let info = await files.info(file) else { return false }
    return !info.isDirectory && info.isExecutable
  }
}
