import Foundation
import VortexPlatform

/// Vortex's plugin for Claude Code: a folder that Vortex writes and `claude` installs from. Seven hooks and a mod tell
/// Vortex what a chat does. No hook waits for Vortex or prints, so none can answer for the person, and without Vortex all
/// of it is silent.
struct ClaudePlugin {
  static let marketplace = "vortex-local"
  static let name = "vortex-notch"
  static let version = "1.0.0"

  /// The path of the socket file that Vortex listens at.
  var socket: String

  /// The folder's files by their paths in it.
  func files() throws -> [String: Data] {
    guard let mod = Bundle.module.url(forResource: "register", withExtension: "js") else { throw CocoaError(.fileNoSuchFile) }
    return [
      ".claude-plugin/marketplace.json": try Self.json([
        "name": Self.marketplace,
        "owner": ["name": "Vortex"],
        "plugins": [
          ["name": Self.name, "source": "./\(Self.name)", "description": "Shows at the notch what Claude Code asks and tells"],
        ],
      ]),
      "\(Self.name)/.claude-plugin/plugin.json": try Self.json([
        "name": Self.name,
        "version": Self.version,
        "description": "Tells Vortex, on this Mac only, what Claude Code asks and tells",
        "author": ["name": "Vortex"],
      ]),
      "\(Self.name)/hooks/hooks.json": try Self.json([
        "description": "Tells Vortex what Claude Code asks and tells",
        "hooks": Dictionary(uniqueKeysWithValues: Self.events.map { ($0, [["hooks": [hook(on: $0)]]]) }),
        "modules": ["./register.js"],
      ]),
      "\(Self.name)/hooks/register.js": Data(
        try String(contentsOf: mod, encoding: .utf8)
          .replacingOccurrences(of: "'__TELL__'", with: Self.string("exec " + curl("-m 2 -o /dev/null --data-binary @-", "mod/$0")))
          .replacingOccurrences(of: "'__LISTEN__'", with: Self.string("exec " + curl("-N -X POST", "answers")))
          .utf8
      ),
    ]
  }

  private static let events = [
    "SessionStart", "UserPromptSubmit", "PermissionRequest", "Elicitation", "Stop", "StopFailure", "SessionEnd",
  ]

  /// Runs in the background, so Claude Code never waits for it; only a chat's end does, for a second at most, as on
  /// 2.1.220 a hook in the background gets no words of it. Of a script only the start is told: `claude` lists it among the
  /// chats, and nothing else tells them apart.
  private func hook(on event: String) -> [String: Any] {
    let isEnd = event == "SessionEnd"
    let unlessScript = event == "SessionStart" ? "" : #"[ "$CLAUDE_CODE_SESSION_ATTENDED" = 0 ] || "#
    var hook: [String: Any] = [
      "type": "command",
      "command": unlessScript + curl("-m \(isEnd ? 1 : 2) -o /dev/null --data-binary @-", "hook") + " || true",
      "timeout": isEnd ? 2 : 3,
    ]
    if !isEnd { hook["async"] = true }
    return hook
  }

  /// A call to Vortex that says who speaks, in the words of Claude Code's own environment. `-q`: whatever the person
  /// keeps in .curlrc has no part in it.
  private func curl(_ options: String, _ path: String) -> String {
    "/usr/bin/curl -q -s \(options) --unix-socket \(ClaudeFinder.shellQuoted(socket)) "
      + #"-H "content-type: application/json" -H "x-pid: $CLAUDE_PID" -H "x-entry: $CLAUDE_CODE_ENTRYPOINT" "#
      + #"-H "x-app: $__CFBundleIdentifier" -H "x-attended: $CLAUDE_CODE_SESSION_ATTENDED" http://vortex/\#(path)"#
  }

  /// The same bytes each time, so a file is written anew only when it says something new.
  private static func json(_ value: Any) throws -> Data {
    try JSONSerialization.data(withJSONObject: value, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
  }

  /// `text` as a string in JavaScript.
  private static func string(_ text: String) throws -> String {
    String(decoding: try JSONSerialization.data(withJSONObject: text, options: [.fragmentsAllowed, .withoutEscapingSlashes]), as: UTF8.self)
  }
}
