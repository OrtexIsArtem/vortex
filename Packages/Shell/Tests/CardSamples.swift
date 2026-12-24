import Foundation
import VortexCore

/// Cards and lines of every shape a feature may ask for, for the tests of how they are laid out and move.
enum CardSamples {
  /// Who asks, and the app their chats are in: Notes stands for it.
  static let feature: FeatureID = "samples"
  private static let app = "com.apple.Notes"

  /// 1, a question with two answers; 2, a long one with none, from another chat; 3, answers too long for one row; 4, a
  /// problem, which starts in the mark; 5, what the person calls for: three chats, the first of which waits with 1; 6 to
  /// 8, permissions: for a command that doesn't fit, for a change and for something dangerous; 9, four options; 10, some of
  /// which can be chosen together; 11, each with a sample, the last one longer than its frame; 12, a plan, which can only
  /// be rejected here. 1, 2, 9, 10 and 11 take own words too.
  static let cards = [
    NotchCard(
      id: "1",
      sender: "Claude",
      topic: "Agents",
      place: "vortex",
      title: "Push two commits?",
      text: "The tests pass, everything is ready",
      buttons: [
        open,
        write("Other…"),
        .init(id: "no", title: "Not yet", kind: .other),
        .init(id: "yes", title: "Yes, push", kind: .main),
      ],
      meters: limits,
      app: app,
      life: .untilAnswered
    ),
    NotchCard(
      id: "2",
      sender: "Claude",
      topic: "Fix the login tests that fail every other night",
      place: "server",
      title: "The login tests depend on the order they run in. Make each of them independent, or fix only the two that fail now?",
      text: "Independent tests take longer and touch eleven files. Fixing two is quick, but the next change may break the others.",
      buttons: [open, write("Answer…")],
      app: app
    ),
    NotchCard(
      id: "3",
      sender: "Claude",
      place: "archive",
      title: "What about the old database?",
      text: "It has 1,240 records, the last one is from November",
      buttons: [
        .init(id: "open", title: "Open chat in the Claude app", kind: .open),
        .init(id: "keep", title: "Move the records and keep it", kind: .other),
        .init(id: "delete", title: "Move the records and delete it", kind: .main),
      ],
      meters: [
        .init(id: "5h", title: "5 hours", value: 0.72),
        .init(id: "week", title: "Week"),
      ],
      metersNote: "as of 14:05",
      life: .untilAnswered
    ),
    NotchCard(
      id: "4",
      sender: "Claude",
      topic: "Agents",
      place: "vortex",
      title: "The servers are overloaded",
      text: "Claude stopped in the middle of the work",
      buttons: [open],
      isProblem: true,
      startsInMark: true
    ),
    NotchCard(
      id: "5",
      sender: "Claude",
      title: "Chats",
      rows: [
        .init(id: "agents", title: "Agents", text: "vortex", note: "waits 3 min", opens: "1"),
        .init(
          id: "login",
          title: "Fix the login tests that fail every other night",
          text: "server",
          note: "works 12 min"
        ),
        .init(id: "archive", title: "archive", note: "done at 14:05", isButton: false),
      ],
      isCalledFor: true
    ),
    permission(
      "6", title: "Run a command?", reason: "Check every package",
      .init(lines: (1...24).flatMap { ["echo \"Package \($0)\"", "swift test --package-path Packages/Package\($0)"] }.map { .init(text: $0) })
    ),
    permission(
      "7", title: "Edit Login.swift?",
      .init(lines: [
        .init(text: "/Users/anna/server/Sources/Login.swift"),
        .init(text: "    guard let user = users[name] else { return nil }", kind: .removed),
        .init(text: "    guard let user = await users.find(name), user.isActive else {", kind: .added),
        .init(text: "      throw LoginError.unknownUser", kind: .added),
        .init(text: "    }", kind: .added),
      ])
    ),
    permission(
      "8", title: "Run a command?", reason: "Start from a clean build",
      .init(lines: [.init(text: "sudo rm -rf build")],
        warning: "Deletes files · Runs as administrator")
    ),
    NotchCard(
      id: "9",
      sender: "Claude",
      topic: "Agents",
      place: "vortex",
      title: "Where should the settings live?",
      rows: [
        .init(id: "0", title: "A file", detail: "Easy to read and to copy to another Mac"),
        .init(id: "1", title: "The database", detail: "One place for everything, with migrations"),
        .init(id: "2", title: "UserDefaults", detail: "The least code, but hard to look into"),
        .init(id: "3", title: "The Keychain", detail: "Only for what is secret"),
      ],
      buttons: [open, write("Other…")],
      meters: limits,
      app: app,
      life: .untilAnswered
    ),
    NotchCard(
      id: "10",
      sender: "Claude",
      topic: "Agents",
      place: "vortex",
      title: "Which notifications should be on? You can choose several.",
      rows: [
        .init(id: "0", title: "A sound", detail: "Short, with a new request"),
        .init(id: "1", title: "A banner", detail: "Pops up on the desktop"),
        .init(id: "2", title: "A badge", detail: "A number on the app’s icon"),
      ],
      takesSeveral: true,
      buttons: [open, write("Other…"), .init(id: "answer", title: "Answer", kind: .main)],
      meters: limits,
      app: app,
      life: .untilAnswered
    ),
    NotchCard(
      id: "11",
      sender: "Claude",
      topic: "Agents",
      place: "vortex",
      title: "Which layout for the card?",
      rows: [
        .init(
          id: "0", title: "Compact", detail: "One line, the least room",
          sample: layout(["Command: ls -la" + "   " + "[Yes] [No]"])
        ),
        .init(
          id: "1", title: "Regular", detail: "A title, a text and buttons",
          sample: layout(["Run a command?", "ls -la", "", "[Yes] [No]"])
        ),
        .init(
          id: "2", title: "Detailed",
          detail: "With all it touches and one more button",
          sample: layout([
            "Run a command?", "ls -la", "", "It reads:", "  ~/vortex", "  ~/vortex/Packages", "",
            "It changes nothing.", "", "[Yes] [No] [Always]",
          ])
        ),
      ],
      buttons: [open, write("Other…")],
      meters: limits,
      app: app,
      life: .untilAnswered
    ),
    NotchCard(
      id: "12",
      sender: "Claude",
      topic: "Agents",
      place: "vortex",
      title: "The plan is ready",
      text: "The cards that are left",
      buttons: [open, .init(id: "reject", title: "Reject", kind: .other)],
      meters: limits,
      app: app,
      life: .untilAnswered
    ),
  ]

  /// Lines in a frame, as Claude draws one.
  private static func layout(_ lines: [String]) -> [String] {
    let width = 36, edge = "+" + String(repeating: "-", count: width + 2) + "+"
    return [edge] + lines.map { "| " + $0.padding(toLength: width, withPad: " ", startingAt: 0) + " |" } + [edge]
  }

  private static func permission(_ id: String, title: String, reason: String? = nil, _ box: NotchCard.Box) -> NotchCard {
    NotchCard(
      id: id,
      sender: "Claude",
      topic: "Agents",
      place: "vortex",
      title: title,
      text: reason,
      box: box,
      buttons: [
        open,
        .init(id: "deny", title: "Deny", kind: .other),
        .init(id: "allow", title: "Allow", kind: .main),
      ],
      meters: limits,
      app: app,
      life: .untilAnswered
    )
  }

  private static let limits: [NotchCard.Meter] = [
    .init(id: "5h", title: "5 hours", value: 0.72),
    .init(id: "week", title: "Week", value: 0.91),
    .init(id: "context", title: "Context", value: 0.48),
  ]

  /// a, one row; b, two rows, and less important.
  static let lines = [
    NotchLine(
      id: "a",
      title: "The 5-hour limit is used up · resets at 16:27",
      staysFor: .seconds(10),
      priority: 1
    ),
    NotchLine(
      id: "b",
      title: "Done in 12 min · Fix the login tests",
      text: "Each test stands on its own now, all 24 pass",
      staysFor: .seconds(3),
      app: app
    ),
  ]

  private static let open = NotchCard.Button(id: "open", title: "Open chat", kind: .open)
  private static func write(_ title: String) -> NotchCard.Button { .init(id: "write", title: title, kind: .write) }
}
