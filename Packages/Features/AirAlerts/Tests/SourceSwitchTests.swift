import Testing

@testable import FeatureAirAlerts

/// Spec B's fallback: alerts.in.ua with the person's token, only while siren.pp.ua is stale.
struct SourceSwitchTests {
  @Test
  func fallbackOnlyAfter30sStaleAndOnlyWithAToken() {
    var sources = SourceSwitch(startedAt: .seconds(0))
    sources.update(at: .seconds(30), hasToken: true)
    #expect(sources.source == .primary)
    sources.update(at: .seconds(31), hasToken: false)
    #expect(sources.source == .primary)

    // Stale counts from the primary's last good answer.
    sources.primaryAnswered(at: .seconds(20))
    sources.primaryFailed()
    sources.update(at: .seconds(50), hasToken: true)
    #expect(sources.source == .primary)
    sources.update(at: .seconds(51), hasToken: true)
    #expect(sources.source == .fallback)

    // Without the token, back to the primary at once.
    sources.update(at: .seconds(52), hasToken: false)
    #expect(sources.source == .primary)
  }

  @Test
  func primaryReturnsAfterThreeGoodResponses() {
    var sources = SourceSwitch(startedAt: .seconds(0))
    sources.update(at: .seconds(31), hasToken: true)
    #expect(sources.source == .fallback)

    sources.primaryAnswered(at: .seconds(40))
    sources.primaryAnswered(at: .seconds(50))
    sources.primaryFailed()
    sources.primaryAnswered(at: .seconds(70))
    sources.primaryAnswered(at: .seconds(80))
    sources.update(at: .seconds(80), hasToken: true)
    #expect(sources.source == .fallback)
    sources.primaryAnswered(at: .seconds(90))
    #expect(sources.source == .primary)
    sources.update(at: .seconds(100), hasToken: true)
    #expect(sources.source == .primary)
  }
}
