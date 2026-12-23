import Foundation
import VortexPlatform

/// Vortex's plugin for Claude Code: a folder that Vortex writes and `claude` installs from. Seven hooks and a mod tell
/// Vortex what a chat does. Only a permission's hook waits and prints: what the person clicked, in Vortex's words. Without
/// Vortex all of it is silent.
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
          .replacingOccurrences(of: "'__TELL__'", with: Self.string("exec " + curl("-m 60 -o /dev/null --data-binary @-", "mod/$0")))
          .replacingOccurrences(of: "'__LISTEN__'", with: Self.string("exec " + curl("-N -X POST", "answers")))
          .utf8
      ),
    ]
  }

  private static let events = [
    "SessionStart", "UserPromptSubmit", "PermissionRequest", "Elicitation", "Stop", "StopFailure", "SessionEnd",
  ]

  /// Runs in the background, so Claude Code never waits for it. Two aren't like that. A chat's end waits a second at most,
  /// as on 2.1.220 a hook in the background gets no words of it. A permission's hook takes a number, or ends, and waits for
  /// the click under it, while Claude Code asks in its own window as well.
  private func hook(on event: String) -> [String: Any] {
    let (command, more): (String, [String: Any]) = switch event {
    case "PermissionRequest":
      // A day is the longest that anyone waits.
      (curl("-m 2 --data-binary @-", "hook") + " | { IFS= read -r n; IFS= read -r p; "
        + #"[ -n "$n" ] && { \#(look) & \#(curl("-N -X POST", "wait/$n")); }; }"#, ["timeout": 86400])
    case "SessionEnd":
      (curl("-m 1 -o /dev/null --data-binary @-", "hook"), ["timeout": 2])
    default:
      (curl("-m 2 -o /dev/null --data-binary @-", "hook"), ["timeout": 3, "async": true])
    }
    // Of a script only the start is told: `claude` lists it among the chats, and nothing else tells them apart.
    let unlessScript = event == "SessionStart" ? "" : #"[ "$CLAUDE_CODE_SESSION_ATTENDED" = 0 ] || "#
    return more.merging(["type": "command", "command": unlessScript + command + " || true"]) { $1 }
  }

  /// The number of a request may come with a file, `p`: this tells where that really lies, past every link, or of a new one
  /// where the nearest folder does that is there. The path is Claude's, so the shell only ever carries it; and the wait goes
  /// on beside it, for a disk that is gone may keep the look for minutes.
  private var look: String {
    #"{ [ -n "$p" ] && { q=$p; until r=$(/usr/bin/stat -f %R -- "$p") || [ -z "$p" ]; do p=${p%/*}; done; "#
      + #"[ -n "$r" ] && printf '%s\n%s' "$r" "${q#"$p"}"; } | \#(curl("-m 2 --data-binary @-", "place/$n")); } >/dev/null 2>&1"#
  }

  /// A call to Vortex that says who speaks, in the words of Claude Code's own environment. `-q`: whatever the person
  /// keeps in .curlrc has no part in it.
  private func curl(_ options: String, _ path: String) -> String {
    "/usr/bin/curl -q -s \(options) --unix-socket \(ClaudeFinder.shellQuoted(socket)) "
      + #"-H "content-type: application/json" -H "x-pid: $CLAUDE_PID" -H "x-entry: $CLAUDE_CODE_ENTRYPOINT" "#
      + #"-H "x-app: $__CFBundleIdentifier" -H "x-attended: $CLAUDE_CODE_SESSION_ATTENDED" "http://vortex/\#(path)""#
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
