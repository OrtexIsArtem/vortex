import Foundation

/// What one should know of a command before allowing it. A hint, not a guard: the same can be said in many other ways.
enum CommandHint: CaseIterable {
  case deletes, runsAsAdministrator, skipsChecks, discards, runsDownload

  var title: String {
    switch self {
    case .deletes: String(localized: "Deletes files", bundle: .module)
    case .runsAsAdministrator: String(localized: "Runs as administrator", bundle: .module)
    case .skipsChecks: String(localized: "Skips the checks", bundle: .module)
    case .discards: String(localized: "Discards uncommitted changes", bundle: .module)
    case .runsDownload: String(localized: "Runs what it downloads", bundle: .module)
    }
  }

  /// Read roughly as a shell does: one command after another, each word by word.
  static func all(in script: String) -> [CommandHint] {
    let commands = script.split { "\n;&|()`".contains($0) }.map { $0.split { $0.isWhitespace || "\"'$<".contains($0) } }
    return allCases.filter { hint in
      switch hint {
      case .deletes: commands.contains { $0.contains { $0 == "rm" || $0.hasSuffix("/rm") } }
      case .runsAsAdministrator: commands.contains { $0.contains("sudo") }
      case .skipsChecks:
        commands.contains { words in
          words.contains("--force") || words.contains("push") && words.contains { $0.contains("f") && $0.first == "-" && !$0.hasPrefix("--") }
        }
      case .discards: commands.contains { $0.contains("reset") && $0.contains("--hard") }
      // `curl … | sh`, `bash <(curl …)`, `sh -c "$(wget …)"`: one right beside the other.
      case .runsDownload:
        zip(commands, commands.dropFirst()).contains { one, next in
          one.loads && next.isShell || one.isShell && !one.dropFirst().contains { $0.first != "-" } && next.loads
        }
      }
    }
  }
}

extension [Substring] {
  fileprivate var loads: Bool { first == "curl" || first == "wget" }
  fileprivate var isShell: Bool {
    drop { $0 == "sudo" }.first.map { ["sh", "bash", "zsh"].contains($0.split(separator: "/").last ?? "") } ?? false
  }
}
