import Foundation
import Testing

@testable import FeatureAgents

/// The files that Vortex writes and Claude Code runs.
struct ClaudePluginTests {
  static let hooksFile = "vortex-notch/hooks/hooks.json"

  struct Hooks: Decodable {
    struct Group: Decodable { var hooks: [Hook] }

    struct Hook: Decodable {
      var type: String
      var command: String
      var timeout: Int
      var async: Bool?
    }

    var hooks: [String: [Group]]
    var modules: [String]
  }

  func hooks(socket: String = "/s") throws -> [String: Hooks.Hook] {
    let file = try #require(ClaudePlugin(socket: socket).files()[Self.hooksFile])
    return try JSONDecoder().decode(Hooks.self, from: file).hooks.compactMapValues { $0.first?.hooks.first }
  }

  static let unlessScript = #"[ "$CLAUDE_CODE_SESSION_ATTENDED" = 0 ] || "#

  /// Vortex gone or hung, a hook still ends by itself, before Claude Code would have to stop it, prints nothing and
  /// never fails; and Claude Code doesn't wait for it, but at a chat's end. A script says only that it is one.
  @Test
  func everyHookIsSilentAndEndsByItself() throws {
    var hooks = try hooks()
    #expect(hooks.keys.sorted() == [
      "Elicitation", "PermissionRequest", "SessionEnd", "SessionStart", "Stop", "StopFailure", "UserPromptSubmit",
    ])
    // The one that waits is below.
    hooks["PermissionRequest"] = nil
    for (event, hook) in hooks {
      let isEnd = event == "SessionEnd"
      #expect(hook.type == "command")
      #expect(hook.command.hasPrefix("\(event == "SessionStart" ? "" : Self.unlessScript)/usr/bin/curl -q -s -m \(isEnd ? 1 : 2) -o /dev/null "))
      #expect(hook.command.hasSuffix(#" "http://vortex/hook" || true"#))
      #expect(hook.timeout == (isEnd ? 2 : 3))
      #expect(hook.async == (isEnd ? nil : true))
    }
    // The mod tells its messages with the same line. Nobody waits for it, so it waits a minute for a Vortex that stands still.
    let line = try #require(hooks["SessionStart"]?.command)
      .replacingOccurrences(of: #"/hook" || true"#, with: #"/mod/$0""#).replacingOccurrences(of: "-m 2 ", with: "-m 60 ")
    #expect(try Mod().value("TELL") == "exec \(line)")
  }

  /// 2 s for a number and 2 s to say where the file lies, then a day for the click. What it does with them HookShellTests
  /// watches.
  @Test
  func aPermissionsHookTakesANumberAndWaits() throws {
    let hooks = try hooks()
    let hook = try #require(hooks["PermissionRequest"])
    #expect(hook.type == "command" && hook.timeout == 86400 && hook.async == nil)
    #expect(hook.command.hasPrefix(Self.unlessScript + "/usr/bin/curl ") && hook.command.hasSuffix("} || true"))
    // The same call as the others', but that its answer is read.
    let call = try #require(hooks["SessionStart"]?.command)
      .replacingOccurrences(of: " || true", with: "").replacingOccurrences(of: " -o /dev/null", with: "")
    let wait = call.replacingOccurrences(of: "-m 2 --data-binary @-", with: "-N -X POST")
    let calls = [call, call.replacingOccurrences(of: "/hook", with: "/place/$n"), wait.replacingOccurrences(of: "/hook", with: "/wait/$n")]
    #expect(calls.map { hook.command.components(separatedBy: $0).count } == [2, 2, 2])
    #expect(hook.command.components(separatedBy: "curl").count == 4)
  }

  /// Allowing and denying is the person's, by a click that only Vortex knows of: nothing in the files knows how to.
  @Test
  func noHookAnswers() throws {
    for (path, file) in try ClaudePlugin(socket: "/s").files() {
      let text = String(decoding: file, as: UTF8.self).lowercased()
      for word in ["decision", "allow", "deny"] {
        #expect(!text.contains(word), "\(path) says \(word)")
      }
    }
  }

  @Test
  func anySocketPathSurvivesTheShellAndJSON() throws {
    let path = #"/Users/it's "me" $HOME/a b"#
    let word = #"'/Users/it'\''s "me" $HOME/a b'"#
    for hook in try hooks(socket: path).values {
      #expect(hook.command.contains(" --unix-socket \(word) "))
    }
    let mod = try Mod(socket: path)
    for line in ["TELL", "LISTEN"] {
      #expect(mod.value(line)?.contains(" --unix-socket \(word) ") == true)
    }
  }
}
