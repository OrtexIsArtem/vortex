import Foundation
import Testing
import VortexCore

/// What stands in a box for a click to allow. Agents' AskTests try the same rule through the tools of Claude Code.
struct WordForWordTests {
  func canShow(_ text: String) -> Bool { NotchCard.Box.canShow(NotchCard.Box.wordForWord(text)) }

  @Test
  func everyLineStandsThereAndNothingHides() {
    let lines = NotchCard.Box.wordForWord("a\n\n\tb\u{200B}\u{202E}c\r", .place)
    #expect(lines.map(\.text) == ["a", "", "\tb⟨U+200B⟩⟨U+202E⟩c⟨U+000D⟩"])
    #expect(lines.allSatisfy { $0.kind == .place })
  }

  @Test
  func noMoreThanAPersonReadsThrough() {
    #expect(canShow(Array(repeating: "x", count: 200).joined(separator: "\n")))
    #expect(!canShow(Array(repeating: "x", count: 201).joined(separator: "\n")))
    #expect(canShow(String(repeating: "x", count: 20_000)) && !canShow(String(repeating: "x", count: 20_001)))
    #expect(canShow("naïve 🎉 Київ") && !canShow("rm א") && !canShow("a\u{0301}\u{0301}\u{0301}\u{0301}"))
  }
}
