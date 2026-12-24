import Foundation
import Testing

/// Each module's docs stay as short as CLAUDE.md asks: docs/README.md, the map, 15 lines or fewer; every other file 60 or
/// fewer.
struct DocsTests {
  @Test
  func everyModulesDocsStayShort() throws {
    let packages = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .deletingLastPathComponent()
    let files = FileManager.default
    let modules = try ["", "Features"].flatMap { folder in
      try files.contentsOfDirectory(at: packages.appending(path: folder), includingPropertiesForKeys: nil)
    }
    var checked = 0
    for module in modules {
      let docs = try? files.contentsOfDirectory(at: module.appending(path: "docs"), includingPropertiesForKeys: nil)
      for doc in docs ?? [] where doc.pathExtension == "md" {
        let name = doc.lastPathComponent, limit = name == "README.md" ? 15 : 60
        let text = try String(contentsOf: doc, encoding: .utf8)
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).count - (text.hasSuffix("\n") ? 1 : 0)
        #expect(lines <= limit, "\(module.lastPathComponent)/docs/\(name) has \(lines) lines; at most \(limit)")
        checked += 1
      }
    }
    #expect(checked > 40)
  }
}
