import Foundation
import Testing

@testable import FeatureAirAlerts

/// Spec B's freshness, the safety rule: stale, failed or missing data never reads as "no alert".
struct FreshnessTests {
  /// A widget's header: nothing while the data is live, "Delayed" under 2 min old, then how long ago it was updated,
  /// Delayed or No data alike; "No data" before any.
  @Test
  func widgetsSayHowOldTheDataIsFrom2Min() {
    var freshness = Freshness()
    freshness.answered(at: .seconds(1000))
    let taken = Date(timeIntervalSince1970: 1_800_000_000)
    func label(after seconds: Int) -> Freshness.Label? {
      Freshness.label(
        freshness.reading(at: .seconds(1000 + seconds)),
        updatedAt: taken,
        now: taken.addingTimeInterval(Double(seconds))
      )
    }
    #expect(label(after: 0) == nil)
    #expect(label(after: 60) == .delayed)
    #expect(label(after: 119) == .delayed)
    #expect(label(after: 120) == .updated(ago: .seconds(120)))
    #expect(freshness.reading(at: .seconds(1600)) == .noData)
    #expect(label(after: 600) == .updated(ago: .seconds(600)))
    #expect(Freshness.label(Freshness().reading(at: .seconds(5)), updatedAt: nil, now: taken) == .noData)
  }

  /// A header over the area's status tells only the age, as the status says Delayed and No data itself. But Small's
  /// status, short of room under a long name or a partial alert, gives up "as last known": Small's header says
  /// "Delayed" in its title's place, so late data never looks live there. Over the map alone, a header tells it all.
  @MainActor
  @Test
  func smallSaysTheDataIsDelayedWhereItsStatusMayNot() {
    let age = Freshness.Label.updated(ago: .seconds(150))
    func told(_ label: Freshness.Label?, overStatus: Bool = true, small: Bool) -> Freshness.Label? {
      WidgetHeader.told(label, isOverStatus: overStatus, isSmall: small)
    }
    #expect(told(.delayed, small: true) == .delayed)
    #expect(told(.delayed, small: false) == nil)
    for small in [false, true] {
      #expect(told(age, small: small) == age)
      #expect(told(.noData, small: small) == nil)
      #expect(told(nil, small: small) == nil)
    }
    for label in [Freshness.Label.delayed, .noData, age] {
      #expect(told(label, overStatus: false, small: false) == label)
    }
  }

  @Test
  func liveOnlyWithin30sAndSnapshotAgeWithin60s() {
    var freshness = Freshness()
    freshness.answered(at: .seconds(100), snapshotAge: .seconds(4))
    #expect(freshness.reading(at: .seconds(100)) == .live)
    #expect(freshness.reading(at: .seconds(130)) == .live)
    #expect(freshness.reading(at: .seconds(131)) == .delayed)

    // A fresh answer with an old snapshot: the source's data is stuck.
    freshness.answered(at: .seconds(200), snapshotAge: .seconds(61))
    #expect(freshness.reading(at: .seconds(200)) == .delayed)
    freshness.answered(at: .seconds(210), snapshotAge: .seconds(60))
    #expect(freshness.reading(at: .seconds(210)) == .live)
  }

  @Test
  func delayedAfter30sAndNoDataAfter3min() {
    var freshness = Freshness()
    #expect(freshness.reading(at: .seconds(0)) == .noData)
    freshness.answered(at: .seconds(10))
    #expect(freshness.reading(at: .seconds(41)) == .delayed)
    #expect(freshness.reading(at: .seconds(190)) == .delayed)
    #expect(freshness.reading(at: .seconds(191)) == .noData)
    freshness.answered(at: .seconds(300))
    #expect(freshness.reading(at: .seconds(300)) == .live)
    // The next edges, just past them: when the feature reads it again.
    #expect(freshness.untilChange(at: .seconds(300)) == .seconds(30) + .milliseconds(1))
    #expect(freshness.untilChange(at: .seconds(340)) == .seconds(140) + .milliseconds(1))
    #expect(freshness.untilChange(at: .seconds(481)) == nil)

    // A snapshot that came 40 s old ages from there: No data 140 s later; one 200 s old is no data at once.
    freshness.answered(at: .seconds(1000), snapshotAge: .seconds(40))
    #expect(freshness.reading(at: .seconds(1140)) == .delayed)
    #expect(freshness.reading(at: .seconds(1141)) == .noData)
    freshness.answered(at: .seconds(2000), snapshotAge: .seconds(200))
    #expect(freshness.reading(at: .seconds(2000)) == .noData)
  }

  @Test
  func afterWakeNeverLiveUntilAGoodResponse() {
    var freshness = Freshness()
    freshness.answered(at: .seconds(0))
    freshness.woke()
    #expect(freshness.reading(at: .seconds(1)) == .delayed)
    freshness.answered(at: .seconds(5))
    #expect(freshness.reading(at: .seconds(5)) == .live)

    // A night's sleep: the clock counted it, so the last answer is long gone.
    freshness.woke()
    #expect(freshness.reading(at: .seconds(8 * 60 * 60)) == .noData)
    freshness.answered(at: .seconds(8 * 60 * 60 + 3))
    #expect(freshness.reading(at: .seconds(8 * 60 * 60 + 3)) == .live)
  }

  /// An answer whose snapshot was taken before the data shown is older, beyond the few seconds two answers about one
  /// snapshot may disagree by; before any answer, none is.
  @Test
  func anAnswerTakenBeforeTheDataShownIsOlder() {
    var freshness = Freshness()
    #expect(!freshness.isOlder(at: .seconds(0), snapshotAge: .seconds(500)))
    // Taken at 98 s.
    freshness.answered(at: .seconds(100), snapshotAge: .seconds(2))
    // Taken at 21 s; at 95 s, as one about the same snapshot whose age read low before; at 110 s.
    #expect(freshness.isOlder(at: .seconds(111), snapshotAge: .seconds(90)))
    #expect(!freshness.isOlder(at: .seconds(111), snapshotAge: .seconds(16)))
    #expect(!freshness.isOlder(at: .seconds(111), snapshotAge: .seconds(1)))
  }

  @Test
  func delayedKeepsAlertedAreasAsLastKnownAndHatchesTheRest() {
    let map = Fixture.map
    let live = map.areas(Fixture.siren, tree: Fixture.regions, reading: .live, at: Fixture.now)
    let delayed = map.areas(Fixture.siren, tree: Fixture.regions, reading: .delayed, at: Fixture.now)
    let noData = map.areas(Fixture.siren, tree: Fixture.regions, reading: .noData, at: Fixture.now)

    // Poltavskyi raion is under its yellow alert, Lvivskyi under none, Nikopolskyi partly, through Nikopol's hromada.
    #expect(live["UA5308"] == .alert(.yellow))
    #expect(live["UA4606"] == .calm)
    #expect(live["UA1208"] == .partial(.red))
    for (shape, state) in live {
      #expect(delayed[shape] == (state == .calm ? .unknown : state), "\(shape)")
    }
    #expect(noData.values.allSatisfy { $0 == .unknown })

    // The hromada keeps its last known alert; one without turns unknown, never calm.
    let delayedStatus = { (place: RegionID) in
      Fixture.siren.status(of: place, in: Fixture.regions, reading: .delayed, at: Fixture.now).air
    }
    #expect(delayedStatus("1060") == .alert(.yellow))
    #expect(delayedStatus("845") == .unknown)
    #expect(Fixture.siren.status(of: "1060", in: Fixture.regions, reading: .noData, at: Fixture.now) == .unknown)
  }
}
