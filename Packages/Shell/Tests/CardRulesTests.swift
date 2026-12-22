import Testing
import VortexCore

@testable import VortexShell

/// The table of what holds a waiting request back (docs/cards.md): the first row that holds decides.
struct CardRulesTests {
  private let claude = "com.anthropic.claudefordesktop"

  private func surroundings(_ holds: some Sequence<Hold>) -> Surroundings {
    var surroundings = Surroundings(frontApp: "com.apple.TextEdit")
    for hold in holds {
      switch hold {
      case .itsApp: surroundings.frontApp = claude
      case .vortexOpen: surroundings.isVortexOpen = true
      case .alarm: surroundings.isAlarmUnseen = true
      case .away: surroundings.isAway = true
      case .typing: surroundings.isTyping = true
      case .placeTaken: surroundings.isPlaceTaken = true
      }
    }
    return surroundings
  }

  @Test
  func theFirstHoldInTheTableWins() {
    let table: [Hold] = [.itsApp, .vortexOpen, .alarm, .away, .typing, .placeTaken]
    #expect(Hold.allCases == table)
    let card = NotchCard.question("push", app: claude)
    #expect(CardRules.hold(on: card, in: surroundings([])) == nil)
    for (row, hold) in table.enumerated() {
      #expect(CardRules.hold(on: card, in: surroundings([hold])) == hold)
      #expect(CardRules.hold(on: card, in: surroundings(table[row...])) == hold)
      for later in table[(row + 1)...] {
        #expect(CardRules.hold(on: card, in: surroundings([later, hold])) == hold, "\(hold) and \(later)")
      }
    }
  }

  /// A request no app shows waits for none, also while an app without a bundle id is in front.
  @Test
  func aRequestWithoutAnAppIsNeverHeldByOne() {
    #expect(CardRules.hold(on: .question("push"), in: Surroundings(frontApp: nil)) == nil)
    #expect(CardRules.hold(on: .question("push"), in: surroundings([.itsApp])) == nil)
  }
}
