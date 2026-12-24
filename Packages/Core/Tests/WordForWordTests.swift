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

  /// A question, or what a button says.
  @Test
  func aLineOfItsOwnIsShortAndHidesNothing() {
    #expect(NotchCard.canShow("Push it?", upTo: 8) && !NotchCard.canShow("Push it?", upTo: 7))
    for text in ["", " \t", "one\ntwo", "a\u{200B}b", "rm א"] { #expect(!NotchCard.canShow(text, upTo: 100), "\(text.debugDescription)") }
    // As long as what draws it: é may be two.
    #expect(!NotchCard.canShow(String(repeating: "e\u{301}", count: 51), upTo: 100))
  }
}
