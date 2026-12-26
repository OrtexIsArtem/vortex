import Foundation
import Testing
import VortexCore

struct NotchEarsTests {
  let timer = NotchIndicator(leading: [.progress(0.7)], trailing: [.text("8:42")], priority: .underway)
  let shelf = NotchIndicator(leading: [.symbol("tray")], trailing: [.text("2")], priority: .arrival)

  @Test
  func noIndicatorsMeansNoEars() {
    #expect(NotchEars(indicators: [:]).isEmpty)
  }

  @Test
  func singleIndicatorSplitsAroundTheNotch() {
    let ears = NotchEars(indicators: ["timer": timer])
    #expect(ears.left == [.progress(0.7)])
    #expect(ears.right == [.text("8:42")])
  }

  @Test
  func twoIndicatorsTakeOneEarEachByPriority() {
    let ears = NotchEars(indicators: ["shelf": shelf, "timer": timer])
    #expect(ears.left == [.progress(0.7), .text("8:42")])
    #expect(ears.right == [.symbol("tray"), .text("2")])
  }

  @Test
  func equalPriorityIsOrderedById() {
    var other = shelf
    other.priority = timer.priority
    let ears = NotchEars(indicators: ["timer": timer, "shelf": other])
    #expect(ears.left == [.symbol("tray"), .text("2")])
  }

  @Test
  func menuBarTextKeepsOnlyText() {
    let ears = NotchEars(indicators: ["shelf": shelf, "timer": timer])
    #expect(ears.menuBarText == "8:42  2")
  }

  /// Every entry gives the left ear to the next in this order, whatever their features' names: a limit to new files, those to
  /// the power being off, that to a countdown, that to what a press has just brought, that to a request, that to danger.
  @Test
  func eachRankGivesWayToTheNext() {
    let ranks: [NotchIndicator.Priority] = [.gauge, .arrival, .situation, .underway, .outcome, .request, .danger]
    for (rank, next) in zip(ranks, ranks.dropFirst()) {
      let ears = NotchEars(indicators: [
        "a": NotchIndicator(leading: [.text("1")], trailing: [], priority: rank),
        "b": NotchIndicator(leading: [.text("2")], trailing: [], priority: next),
      ])
      #expect(ears.leftFeature == "b" && ears.rightFeature == "a", "\(rank), \(next)")
    }
  }

  /// A word says in the menu bar what an entry's symbols say in the ears, once, before the entry's own texts.
  @Test
  func aWordStandsForItsSymbolsInTheMenuBar() {
    let mark = NotchIndicator(leading: [.symbol("ellipsis.bubble"), .text("2")], trailing: [], priority: .request, word: "Waiting")
    #expect(NotchEars(indicators: ["claude": mark, "timer": timer]).menuBarText == "Waiting  2  8:42")
    #expect(NotchEars(indicators: ["claude": mark]).menuBarText == "Waiting  2")
  }

  // MARK: An entry for both ears that fits one

  /// Each on a side of its own, and what is left of them in one ear: the larger.
  let limits = NotchIndicator(
    leading: [.text("5h 72%")], trailing: [.text("w 91%")], inOneEar: [.text("w 91%")], priority: .gauge
  )

  @Test
  func aloneBothSidesKeepTheirs() {
    let ears = NotchEars(indicators: ["agents": limits])
    #expect(ears.left == [.text("5h 72%")] && ears.right == [.text("w 91%")])
    #expect(ears.leftFeature == "agents" && ears.rightFeature == "agents")
  }

  @Test
  func besideAnotherSignOnlyWhatFitsOneEar() {
    let ears = NotchEars(indicators: ["agents": limits, "timer": timer])
    #expect(ears.left == [.progress(0.7), .text("8:42")] && ears.right == [.text("w 91%")])
    #expect(ears.leftFeature == "timer" && ears.rightFeature == "agents")
    // Also at the left, over an entry that matters less.
    var first = limits
    first.priority = .danger
    #expect(NotchEars(indicators: ["agents": first, "timer": timer]).left == [.text("w 91%")])
  }

  @Test
  func besideTwoSignsItWaits() {
    let ears = NotchEars(indicators: ["agents": limits, "timer": timer, "shelf": shelf])
    #expect(ears.left == [.progress(0.7), .text("8:42")] && ears.right == [.symbol("tray"), .text("2")])
  }

  /// A request of the same feature waits, or its card is out: that says more.
  @Test(arguments: [[NotchIndicator.Item.symbol("ellipsis.bubble")], []])
  func theMarkTakesItsPlace(items: [NotchIndicator.Item]) {
    let mark = NotchIndicator(leading: items, trailing: [], priority: .request, insteadOf: "agents")
    #expect(NotchEars(indicators: ["agents": limits, "mark": mark]) == NotchEars(indicators: ["mark": mark]))
    let ears = NotchEars(indicators: ["agents": limits, "mark": mark, "timer": timer])
    #expect(ears == NotchEars(indicators: ["mark": mark, "timer": timer]))
  }

  /// Without a notch the same signs are words beside the icon, and a click there is meant for one of them.
  @Test
  func whoseTextIsInTheMenuBar() {
    let ears = NotchEars(indicators: ["agents": limits, "timer": timer])
    #expect(ears.menuBarText == "8:42  w 91%")
    func feature(at x: CGFloat) -> FeatureID? { ears.feature(inMenuBarAt: x) { CGFloat($0.count) } }
    #expect(feature(at: 0) == "timer" && feature(at: 3.9) == "timer" && feature(at: 6) == "agents")
    // The gap goes with what it follows, and so does the rest of the button.
    #expect(feature(at: 5.9) == "timer" && feature(at: 40) == "agents")
    #expect(feature(at: -0.1) == nil && NotchEars().feature(inMenuBarAt: 3) { _ in 1 } == nil)
    let mark = NotchIndicator(leading: [.symbol("ellipsis.bubble"), .text("2")], trailing: [], priority: .request, word: "Waiting")
    let both = NotchEars(indicators: ["mark": mark, "timer": timer])
    #expect(both.feature(inMenuBarAt: 8) { CGFloat($0.count) } == "mark")
    #expect(both.feature(inMenuBarAt: 12) { CGFloat($0.count) } == "timer")
  }

  /// The mark of a waiting request takes its feature's ears, and so does its card, which shows none itself. The feature's
  /// own entry still flashes and alarms.
  @Test(arguments: [[NotchIndicator.Item.symbol("ellipsis.bubble")], []])
  func anEntryTakesTheEarsOfTheFeatureItStandsFor(items: [NotchIndicator.Item]) {
    let own = NotchIndicator(leading: [.symbol("sparkles")], trailing: [.text("2")], priority: .danger, flash: 1, alarm: 1)
    let mark = NotchIndicator(leading: items, trailing: [], priority: .request, insteadOf: "claude")
    let indicators = ["claude": own, "mark": mark, "timer": timer]
    let ears = NotchEars(indicators: indicators)
    #expect(ears.leftFeature == (items.isEmpty ? "timer" : "mark") && ears.rightFeature == "timer")
    var seen: [FeatureID: Int] = [:]
    #expect(NotchEars.flash(indicators, seen: &seen) != nil)
    #expect(NotchEars.unseenAlarm(indicators, seen: [:]) != nil)
  }

  @Test
  func flashesOnlyWhenTheNumberGrowsInTheColorAskedFor() {
    var seen: [FeatureID: Int] = [:]
    let blue = ColorValue(hex: 0x5AC8FA)
    let shelf = { (flash: Int) in NotchIndicator(leading: [], trailing: [.text("1")], flash: flash, flashColor: blue) }
    #expect(NotchEars.flash(["shelf": shelf(0)], seen: &seen) == nil)
    #expect(NotchEars.flash(["shelf": shelf(1)], seen: &seen) == blue)
    #expect(NotchEars.flash(["shelf": shelf(1), "timer": shelf(0)], seen: &seen) == nil)
    // Hidden, then back with the same number: no flash.
    #expect(NotchEars.flash([:], seen: &seen) == nil)
    #expect(NotchEars.flash(["shelf": shelf(1)], seen: &seen) == nil)
    #expect(NotchEars.flash(["shelf": shelf(2)], seen: &seen) == blue)
  }

  @Test
  func anAlarmStaysUnseenUntilSeenAndANewNumberStartsAnother() {
    var seen: [FeatureID: Int] = [:]
    let orange = ColorValue(hex: 0xFF9F43)
    let timer = { (alarm: Int?) in NotchIndicator(leading: [], trailing: [], flashColor: orange, alarm: alarm) }
    #expect(NotchEars.unseenAlarm(["timer": timer(nil)], seen: seen) == nil)
    #expect(NotchEars.unseenAlarm(["timer": timer(1)], seen: seen) == orange)
    // Asked again, it is still unseen: nothing but seeing it ends it.
    #expect(NotchEars.unseenAlarm(["timer": timer(1)], seen: seen) == orange)
    NotchEars.seeAlarms(["timer": timer(1)], seen: &seen)
    #expect(NotchEars.unseenAlarm(["timer": timer(1)], seen: seen) == nil)
    #expect(NotchEars.unseenAlarm(["timer": timer(2)], seen: seen) == orange)
    // Ended by the feature before anyone saw it.
    #expect(NotchEars.unseenAlarm(["timer": timer(nil)], seen: seen) == nil)
    // A feature that counts from the start again still rings.
    NotchEars.seeAlarms(["timer": timer(2)], seen: &seen)
    #expect(NotchEars.unseenAlarm(["timer": timer(1)], seen: seen) == orange)
  }

  @Test
  func indicatorsWithoutItemsShowNoEars() {
    let flashOnly = NotchIndicator(leading: [], trailing: [], priority: .danger, flash: 3)
    #expect(NotchEars(indicators: ["shelf": flashOnly]).isEmpty)
    let ears = NotchEars(indicators: ["shelf": flashOnly, "timer": timer])
    #expect(ears.left == [.progress(0.7)])
    #expect(ears.right == [.text("8:42")])
  }

  @Test
  func earsKnowTheirFeatures() {
    let timer = NotchIndicator(leading: [.progress(0.5)], trailing: [.text("8:42")], priority: .underway)
    let shelf = NotchIndicator(leading: [.symbol("tray.full")], trailing: [.text("2")])
    let one = NotchEars(indicators: ["timer": timer])
    #expect(one.leftFeature == "timer")
    #expect(one.rightFeature == "timer")
    let two = NotchEars(indicators: ["timer": timer, "shelf": shelf])
    #expect(two.leftFeature == "timer")
    #expect(two.rightFeature == "shelf")
    #expect(NotchEars().leftFeature == nil)
  }

  /// Each ear draws its symbols in its own indicator's tint, as an alert's level; one indicator tints both, and an
  /// indicator without a tint leaves its ear as it always was.
  @Test
  func earsDrawSymbolsInTheIndicatorsTint() {
    let red = ColorValue(hex: 0xE5484D)
    let alert = NotchIndicator(leading: [.symbol("megaphone.fill")], trailing: [.text("14 min")], priority: .danger, tint: red)
    let one = NotchEars(indicators: ["airalerts": alert])
    #expect(one.leftTint == red && one.rightTint == red)
    let two = NotchEars(indicators: ["airalerts": alert, "timer": timer])
    #expect(two.leftFeature == "airalerts" && two.leftTint == red)
    #expect(two.rightFeature == "timer" && two.rightTint == nil)
    #expect(NotchEars(indicators: ["timer": timer]).leftTint == nil)
  }

  @Test
  func aPointOnAnEarBelongsToItsFeature() {
    let ears = NotchEars(left: [.text("8:42")], right: [.text("2")], leftFeature: "timer", rightFeature: "shelf")
    // 300 pt wide with a 180 pt cutout in the middle: 60 pt on each side.
    #expect(ears.feature(atX: 30, width: 300, notchWidth: 180) == "timer")
    #expect(ears.feature(atX: 150, width: 300, notchWidth: 180) == nil)
    #expect(ears.feature(atX: 280, width: 300, notchWidth: 180) == "shelf")
  }
}
