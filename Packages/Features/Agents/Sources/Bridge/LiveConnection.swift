import ComposableArchitecture
import Foundation
import VortexPlatform

/// Vortex's plugin in Claude Code. It comes and goes with the few commands `claude` has for it, and what `claude` lists
/// has the last word, whatever a command says of itself.
struct LiveConnection: Sendable {
  /// Vortex's own: the plugin's files and the socket file lie in it.
  let folder: URL

  var socket: URL { folder.appending(path: "vortex.sock") }
  private var pluginFolder: URL { folder.appending(path: "plugin") }
  private static let plugin = "\(ClaudePlugin.name)@\(ClaudePlugin.marketplace)"

  @Dependency(\.claudeCodeClient) private var claude
  @Dependency(\.fileClient) private var files

  func connect() async -> ClaudeConnection.Outcome {
    do {
      let copy = try await copy()
      // With a longer path nothing would ever be heard.
      guard socket.path.utf8.count <= LocalSocketClient.longestPath, await refresh() else { return .failed }
      let outcome = await install(with: copy)
      // What was done all the same goes again, or the plugin would come alive once the person mends what stopped it, such
      // as a slip in his settings.json.
      if outcome != .connected { _ = await claude.run(copy, .removeMarketplace(ClaudePlugin.marketplace)) }
      return outcome
    } catch {
      return error
    }
  }

  private func install(with copy: URL) async -> ClaudeConnection.Outcome {
    var words = ""
    for command in [ClaudeCommand.addMarketplace(pluginFolder), .install(plugin: Self.plugin)] {
      guard let output = await claude.run(copy, command) else { return .failed }
      words += String(decoding: output.stdout + output.stderr, as: UTF8.self)
    }
    if await plugin(in: copy)?.first?.isOn == true { return .connected }
    return words.contains("policy") ? .forbidden : .failed
  }

  /// Takes all of ours away, also what is left of a plugin that was switched off or uninstalled inside Claude Code.
  func disconnect() async -> Bool {
    do {
      let copy = try await copy()
      // The chats that are open keep the hooks until they end, and show an error at each one while the plugin's folder
      // is missing. Erase Data has just deleted it, so an empty one stays.
      let left = pluginFolder.appending(path: ClaudePlugin.name)
      if await files.info(left) == nil { try? await files.write(Data(), left.appending(path: ".keep")) }
      guard await hasMarketplace(copy) != false else { return true }
      _ = await claude.run(copy, .removeMarketplace(ClaudePlugin.marketplace))
      return await hasMarketplace(copy) == false
    } catch {
      return error != .failed
    }
  }

  /// Whether `claude` knows our marketplace. It is the first to come and the last to go, and takes all the rest along; nil
  /// without an answer.
  private func hasMarketplace(_ copy: URL) async -> Bool? {
    await claude.answer(of: copy, to: .marketplaces, as: [ListedMarketplace].self)?.contains { $0.name == ClaudePlugin.marketplace }
  }

  func isConnected() async -> Bool? {
    do {
      return try await plugin(in: copy()).map { $0.first?.isOn == true }
    } catch {
      return error == .failed ? nil : false
    }
  }

  /// Writes the plugin's files that differ from this Vortex's; false when the disk refuses.
  @discardableResult
  func refresh() async -> Bool {
    do {
      for (path, data) in try ClaudePlugin(socket: socket.path).files() {
        let file = pluginFolder.appending(path: path)
        if (try? await files.read(file)) != data { try await files.write(data, file) }
      }
      return true
    } catch {
      return false
    }
  }

  /// The `claude` to ask: the first copy from 2.1.78 on, where the hook on errors came. Throws why there is none.
  func copy() async throws(ClaudeConnection.Outcome) -> URL {
    var problem = ClaudeConnection.Outcome.notInstalled
    for copy in await claude.copies() {
      let words = await claude.run(copy, .version).map { String(decoding: $0.stdout, as: UTF8.self) }
      if let version = words?.firstMatch(of: /([0-9.]+) \(Claude Code\)/)?.1 {
        if !AppVersion.isNewer("2.1.78", than: String(version)) { return copy }
        problem = .tooOld
      } else {
        problem = .failed
      }
    }
    throw problem
  }

  /// The plugin as `claude` lists it: empty when it isn't there, nil without an answer.
  func plugin(in copy: URL) async -> [ListedPlugin]? {
    await claude.answer(of: copy, to: .plugins, as: [ListedPlugin].self)?.filter { $0.id == Self.plugin }
  }
}

/// One plugin of `claude plugin list --json`.
struct ListedPlugin: Decodable {
  var id: String
  var enabled: Bool?
  var errors: [String]?
  /// Such as 2026-12-22T22:34:58.479Z.
  var installedAt: String?

  var isOn: Bool { enabled == true && errors?.isEmpty != false }
  var cameAt: Date? { installedAt.flatMap { try? Date($0, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) } }
}

/// One marketplace of `claude plugin marketplace list --json`.
private struct ListedMarketplace: Decodable {
  var name: String
}

/// Why there is no `claude` to ask.
extension ClaudeConnection.Outcome: Error {}

extension ClaudeCodeClient {
  /// What a copy of `claude` answers in JSON; nil when it doesn't.
  func answer<Answer: Decodable>(of copy: URL, to command: ClaudeCommand, as type: Answer.Type) async -> Answer? {
    guard let output = await run(copy, command) else { return nil }
    return try? JSONDecoder().decode(type, from: output.stdout)
  }
}
