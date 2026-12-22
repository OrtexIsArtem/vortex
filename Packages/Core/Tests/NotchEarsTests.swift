import Testing
import VortexCore

struct NotchEarsTests {
  let timer = NotchIndicator(leading: [.progress(0.7)], trailing: [.text("8:42")], priority: 10)
  let shelf = NotchIndicator(leading: [.symbol("tray")], trailing: [.text("2")], priority: 5)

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

  /// A word says in the menu bar what an entry's symbols say in the ears, once, before the entry's own texts.
  @Test
  func aWordStandsForItsSymbolsInTheMenuBar() {
    let mark = NotchIndicator(leading: [.symbol("ellipsis.bubble"), .text("2")], trailing: [], priority: 18, word: "Waiting")
    #expect(NotchEars(indicators: ["claude": mark, "timer": timer]).menuBarText == "Waiting  2  8:42")
    #expect(NotchEars(indicators: ["claude": mark]).menuBarText == "Waiting  2")
  }

  /// The mark of a waiting request takes its feature's ears, and so does its card, which shows none itself. The feature's
  /// own entry still flashes and alarms.
  @Test(arguments: [[NotchIndicator.Item.symbol("ellipsis.bubble")], []])
  func anEntryTakesTheEarsOfTheFeatureItStandsFor(items: [NotchIndicator.Item]) {
    let own = NotchIndicator(leading: [.symbol("sparkles")], trailing: [.text("2")], priority: 30, flash: 1, alarm: 1)
    let mark = NotchIndicator(leading: items, trailing: [], priority: 18, insteadOf: "claude")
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
    let flashOnly = NotchIndicator(leading: [], trailing: [], priority: 20, flash: 3)
    #expect(NotchEars(indicators: ["shelf": flashOnly]).isEmpty)
    let ears = NotchEars(indicators: ["shelf": flashOnly, "timer": timer])
    #expect(ears.left == [.progress(0.7)])
    #expect(ears.right == [.text("8:42")])
  }

  @Test
  func earsKnowTheirFeatures() {
    let timer = NotchIndicator(leading: [.progress(0.5)], trailing: [.text("8:42")], priority: 10)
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
    let alert = NotchIndicator(leading: [.symbol("megaphone.fill")], trailing: [.text("14 min")], priority: 25, tint: red)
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
