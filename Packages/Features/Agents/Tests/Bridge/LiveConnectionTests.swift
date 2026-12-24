import ComposableArchitecture
import Foundation
import Testing
import VortexPlatform

@testable import FeatureAgents

/// The plugin comes and goes through a stand-in `claude`, with a disk in memory.
struct LiveConnectionTests {
  static let folder = URL(fileURLWithPath: "/Users/me/Vortex/Agents")
  static let own = URL(fileURLWithPath: "/opt/homebrew/bin/claude")
  static let apps = URL(fileURLWithPath: "/Users/me/Claude/claude")
  static let isThere = #"[{"id":"other@market","enabled":true},{"id":"vortex-notch@vortex-local","enabled":true,"installedAt":"2026-12-22T22:34:58.479Z"}]"#

  /// Every file written and every command run, in order.
  let done = LockIsolated<[String]>([])
  let disk = LockIsolated<[String: Data]>([:])
  /// What `claude` lists of the marketplaces, nil without an answer. Ours is there whatever became of the plugin.
  let marketplaces = LockIsolated<String?>(#"[{"name":"other"},{"name":"vortex-local","source":"directory"}]"#)

  /// Copies of `claude` by their versions, nil for one that doesn't answer; what they list of the plugins at the end; what
  /// they say to all else, each time refusing it; the command at which they hang until they are stopped.
  func connection(
    _ copies: [(URL, String?)] = [(own, "2.1.355")], lists list: String?, says words: String = "",
    hangsAt hanging: ClaudeCommand? = nil, folder: URL = folder
  ) -> LiveConnection {
    withDependencies {
      $0.claudeCodeClient.copies = { copies.map(\.0) }
      $0.claudeCodeClient.run = { [done, marketplaces] claude, command in
        done.withValue { $0.append("\(claude == Self.own ? "own" : "app's") \(command)") }
        switch command {
        case hanging: return nil
        case .version: return copies.first { $0.0 == claude }?.1.map { .init(exitCode: 0, stdout: Data("\($0) (Claude Code)\n".utf8)) }
        case .plugins: return list.map { .init(exitCode: 0, stdout: Data($0.utf8)) }
        case .marketplaces: return marketplaces.value.map { .init(exitCode: 0, stdout: Data($0.utf8)) }
        case .removeMarketplace where words.isEmpty:
          marketplaces.withValue { if $0 != nil { $0 = "[]" } }
          return .init(exitCode: 0)
        default: return .init(exitCode: words.isEmpty ? 0 : 1, stderr: Data(words.utf8))
        }
      }
      $0.fileClient.info = { [disk] file in
        disk.value.keys.contains { $0.hasPrefix(file.path) } ? FileInfo(size: nil, isDirectory: true) : nil
      }
      $0.fileClient.read = { [disk] file in
        guard let data = disk.value[file.path] else { throw CocoaError(.fileNoSuchFile) }
        return data
      }
      $0.fileClient.write = { [disk, done] data, file in
        disk.withValue { $0[file.path] = data }
        done.withValue { $0.append("write \(file.path.replacingOccurrences(of: "/Users/me/Vortex/Agents/plugin/", with: ""))") }
      }
    } operation: {
      LiveConnection(folder: folder)
    }
  }

  @Test
  func theFilesAreThereBeforeAnythingIsInstalled() async {
    #expect(await connection(lists: Self.isThere).connect() == .connected)
    let done = done.value
    #expect(done.first == "own --version")
    #expect(Set(done.dropFirst().prefix(4)) == [
      "write .claude-plugin/marketplace.json", "write vortex-notch/.claude-plugin/plugin.json",
      "write vortex-notch/hooks/hooks.json", "write vortex-notch/hooks/register.js",
    ])
    #expect(Array(done.dropFirst(5)) == [
      "own plugin marketplace add \(Self.folder.appending(path: "plugin").path)", "own plugin install vortex-notch@vortex-local",
      "own plugin list --json",
    ])
  }

  @Test
  func anOldCommandGivesWayToTheAppsCopy() async {
    #expect(await connection([(Self.own, "2.1.77"), (Self.apps, "2.1.355")], lists: Self.isThere).connect() == .connected)
    #expect(done.value.filter { $0.hasPrefix("own") } == ["own --version"])
    #expect(done.value.last == "app's plugin list --json")
  }

  @Test
  func allTooOld() async {
    let connection = connection([(Self.own, "2.1.9"), (Self.apps, "2.1.77")], lists: Self.isThere)
    #expect(await connection.connect() == .tooOld)
    #expect(await connection.isConnected() == false)
    #expect(Set(done.value) == ["own --version", "app's --version"])
  }

  @Test
  func notInstalled() async {
    let connection = connection([], lists: nil)
    #expect(await connection.connect() == .notInstalled)
    #expect(await connection.isConnected() == false)
    #expect(await connection.disconnect())
    #expect(done.value == [])
  }

  @Test
  func aCompanysBlock() async {
    let words = "✘ Failed to add marketplace: Marketplace source '/Users/me/Vortex' is blocked by enterprise policy."
    #expect(await connection(lists: "[]", says: words).connect() == .forbidden)
    #expect(await connection(lists: "[]", says: "✘ No space left on device").connect() == .failed)
    // It doesn't matter what a command said of itself once the plugin is there.
    #expect(await connection(lists: Self.isThere, says: words).connect() == .connected)
  }

  /// A slip in the person's settings.json lets the commands do half of it, and the plugin would come alive as he mends that.
  @Test
  func aFailedConnectionTakesBackWhatItsCommandsDid() async {
    #expect(await connection(lists: "[]").connect() == .failed)
    #expect(done.value.suffix(2) == ["own plugin list --json", "own plugin marketplace remove vortex-local"])
    // Nor does it wait for more of a `claude` that hangs.
    done.setValue([])
    #expect(await connection(lists: Self.isThere, hangsAt: .install(plugin: "vortex-notch@vortex-local")).connect() == .failed)
    #expect(done.value.suffix(2) == ["own plugin install vortex-notch@vortex-local", "own plugin marketplace remove vortex-local"])
  }

  /// No socket can have a path of more than 103 bytes.
  @Test
  func aHomeFolderWithALongNameCantConnect() async {
    let folder = URL(fileURLWithPath: "/Users/\(String(repeating: "x", count: 90))/Agents")
    #expect(await connection(lists: Self.isThere, folder: folder).connect() == .failed)
    #expect(done.value == ["own --version"])
  }

  @Test
  func switchedOffOrBrokenIsNotConnected() async {
    #expect(await connection(lists: Self.isThere).isConnected() == true)
    #expect(await connection(lists: "[]").isConnected() == false)
    let off = Self.isThere.replacingOccurrences(of: #"local","enabled":true"#, with: #"local","enabled":false"#)
    #expect(await connection(lists: off).isConnected() == false)
    let broken = Self.isThere.replacingOccurrences(of: #"8.479Z"}"#, with: #"8.479Z","errors":["cache-miss"]}"#)
    #expect(await connection(lists: broken).isConnected() == false)
    #expect(await connection(lists: broken).connect() == .failed)
    // Without an answer nobody knows.
    #expect(await connection(lists: nil).isConnected() == nil)
    #expect(await connection([(Self.own, nil)], lists: Self.isThere).isConnected() == nil)
  }

  /// Switched off or uninstalled inside Claude Code, the plugin leaves its marketplace: with that all of ours goes.
  @Test
  func removalIsJudgedByTheMarketplace() async {
    disk.setValue(["/Users/me/Vortex/Agents/plugin/vortex-notch/hooks/register.js": Data()])
    #expect(await !connection(lists: nil, says: "✘ EPERM: operation not permitted").disconnect())
    done.setValue([])
    #expect(await connection(lists: nil).disconnect())
    #expect(done.value == [
      "own --version", "own plugin marketplace list --json", "own plugin marketplace remove vortex-local", "own plugin marketplace list --json",
    ])
    // Without an answer nobody knows.
    marketplaces.setValue(nil)
    #expect(await !connection(lists: nil).disconnect())
    #expect(await !connection([(Self.own, nil)], lists: nil).disconnect())
  }

  /// The feature takes the plugin along without knowing whether there is any.
  @Test
  func whereNothingOfOursIsNothingIsRemoved() async {
    disk.setValue(["/Users/me/Vortex/Agents/plugin/vortex-notch/hooks/register.js": Data()])
    marketplaces.setValue(#"[{"name":"other"}]"#)
    #expect(await connection(lists: nil).disconnect())
    #expect(done.value == ["own --version", "own plugin marketplace list --json"])
  }

  /// Erase Data deletes the plugin's files, maybe after the plugin has gone; an open chat would show an error at each hook
  /// without the folder.
  @Test(arguments: [true, false])
  func erasedTheFolderThatOpenChatsAskForStaysEmpty(isThere: Bool) async {
    if !isThere { marketplaces.setValue("[]") }
    #expect(await connection(lists: nil).disconnect())
    #expect(disk.value == ["/Users/me/Vortex/Agents/plugin/vortex-notch/.keep": Data()])
  }

  @Test
  func sameFilesAreNotWrittenAgain() async {
    let connection = connection(lists: nil)
    #expect(await connection.refresh())
    #expect(done.value.count == 4)
    #expect(await connection.refresh())
    #expect(done.value.count == 4)
    // An older Vortex wrote it.
    disk.withValue { $0["/Users/me/Vortex/Agents/plugin/vortex-notch/hooks/register.js"] = Data() }
    #expect(await connection.refresh())
    #expect(done.value.last == "write vortex-notch/hooks/register.js" && done.value.count == 5)
  }
}
