import Foundation
import Testing

/// Each module's docs stay as short as CLAUDE.md asks: docs/README.md, the map, 15 lines or fewer; behavior.md,
/// settings.md, data.md and contracts.md 60 or fewer each.
struct DocsTests {
  @Test
  func everyModulesDocsStayShort() throws {
    let packages = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .deletingLastPathComponent()
    let files = FileManager.default
    let modules = try ["", "Features"].flatMap { folder in
      try files.contentsOfDirectory(at: packages.appending(path: folder), includingPropertiesForKeys: nil)
    }
    let limits = ["README.md": 15, "behavior.md": 60, "settings.md": 60, "data.md": 60, "contracts.md": 60]
    var checked = 0
    for module in modules {
      for (name, limit) in limits {
        let doc = module.appending(path: "docs/\(name)")
        guard let text = try? String(contentsOf: doc, encoding: .utf8) else { continue }
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).count - (text.hasSuffix("\n") ? 1 : 0)
        #expect(lines <= limit, "\(module.lastPathComponent)/docs/\(name) has \(lines) lines; at most \(limit)")
        checked += 1
      }
    }
    #expect(checked > 40)
  }
}
