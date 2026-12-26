import ComposableArchitecture
import Foundation

/// What a feature shows in the closed notch: small "ears" on both sides of the cutout.
public struct NotchIndicator: Equatable, Sendable {
  public enum Item: Equatable, Sendable {
    /// SF Symbol name.
    case symbol(String)
    /// Short text such as "8:42" or "2".
    case text(String)
    /// Progress ring, 0…1.
    case progress(Double)
  }

  /// What an entry means to the person, from what can wait the longest to what can't wait at all. When several features show
  /// something, the one furthest down this list takes the left ear and the next one the right: a feature says what its entry
  /// is, never whose ear it takes.
  public enum Priority: Comparable, Sendable {
    /// A number to keep an eye on, as how much of a limit is used.
    case gauge
    /// Something that came by itself and can wait, as new files; also an entry that doesn't say what it is.
    case arrival
    /// How things are around the person for a while, as the power being off.
    case situation
    /// What the person has set going, as a countdown.
    case underway
    /// What came of the person's press a moment ago, gone again in a moment.
    case outcome
    /// Somebody waits for the person's answer.
    case request
    /// The person may be in danger.
    case danger
  }

  public var leading: [Item]
  public var trailing: [Item]
  /// What it shows while another entry has the other ear; nil: `leading` and `trailing` together.
  public var inOneEar: [Item]?
  public var priority: Priority
  /// Add one to make the notch flash once, e.g. when a new file lands on the shelf. Only growth counts:
  /// an indicator that is removed and comes back with the same number does not flash.
  public var flash: Int
  /// The color of that flash: a glow around the notch that spreads past its edges.
  public var flashColor: ColorValue
  /// An alarm, such as the timer's time up: the notch flashes in `flashColor` again and again until the user has seen
  /// it, by pointing at the notch or opening the window. A new number starts a new alarm; nil ends it unseen.
  public var alarm: Int?
  /// The color of its symbols in the ears, as an alert's level; nil draws them as the text is drawn. The text keeps
  /// the notch's own color.
  public var tint: ColorValue?
  /// The menu bar's word for an entry whose symbols say nothing there, as "Waiting": on a display without a notch only
  /// texts show, beside the icon.
  public var word: String?
  /// The feature whose ears this entry takes: that one's own entry shows none meanwhile, though it still flashes and
  /// alarms. The shell's alone, for a feature's request at the notch: the mark, or nothing while its card is out.
  public var insteadOf: FeatureID?

  /// An indicator with no items shows no ears; it can still flash the notch.
  public init(
    leading: [Item],
    trailing: [Item],
    inOneEar: [Item]? = nil,
    priority: Priority = .arrival,
    flash: Int = 0,
    flashColor: ColorValue = .white,
    alarm: Int? = nil,
    tint: ColorValue? = nil,
    word: String? = nil,
    insteadOf: FeatureID? = nil
  ) {
    self.leading = leading
    self.trailing = trailing
    self.inOneEar = inOneEar
    self.priority = priority
    self.flash = flash
    self.flashColor = flashColor
    self.alarm = alarm
    self.tint = tint
    self.word = word
    self.insteadOf = insteadOf
  }
}

/// How indicators are laid out around the notch.
///
/// One indicator: its leading items go left of the cutout, trailing items right.
/// Two or more: the highest priority fills the left ear, the next one the right ear, each with what it has for one ear;
/// the rest wait.
public struct NotchEars: Equatable, Sendable {
  public var left: [NotchIndicator.Item]
  public var right: [NotchIndicator.Item]
  /// The features whose indicators fill the ears; a hover or a click on an ear opens its feature.
  public var leftFeature: FeatureID?
  public var rightFeature: FeatureID?
  /// The color of each ear's symbols: its indicator's `tint`.
  public var leftTint: ColorValue?
  public var rightTint: ColorValue?
  /// The word each ear's entry has for the menu bar; an entry that fills both ears says it once, at the left.
  public var leftWord: String?
  public var rightWord: String?

  public var isEmpty: Bool { left.isEmpty && right.isEmpty }

  public init(
    left: [NotchIndicator.Item] = [],
    right: [NotchIndicator.Item] = [],
    leftFeature: FeatureID? = nil,
    rightFeature: FeatureID? = nil,
    leftTint: ColorValue? = nil,
    rightTint: ColorValue? = nil,
    leftWord: String? = nil,
    rightWord: String? = nil
  ) {
    self.left = left
    self.right = right
    self.leftFeature = leftFeature
    self.rightFeature = rightFeature
    self.leftTint = leftTint
    self.rightTint = rightTint
    self.leftWord = leftWord
    self.rightWord = rightWord
  }

  public init(indicators: [FeatureID: NotchIndicator]) {
    let replaced = Set(indicators.values.compactMap(\.insteadOf))
    let ranked = indicators
      .filter { !replaced.contains($0.key) && (!$0.value.leading.isEmpty || !$0.value.trailing.isEmpty) }
      .sorted { $0.value.priority != $1.value.priority ? $0.value.priority > $1.value.priority : $0.key < $1.key }
    switch ranked.count {
    case 0:
      self.init()
    case 1:
      let (id, indicator) = ranked[0]
      self.init(
        left: indicator.leading,
        right: indicator.trailing,
        leftFeature: id,
        rightFeature: id,
        leftTint: indicator.tint,
        rightTint: indicator.tint,
        leftWord: indicator.word
      )
    default:
      let (first, second) = (ranked[0], ranked[1])
      self.init(
        left: first.value.inOneEar ?? first.value.leading + first.value.trailing,
        right: second.value.inOneEar ?? second.value.leading + second.value.trailing,
        leftFeature: first.key,
        rightFeature: second.key,
        leftTint: first.value.tint,
        rightTint: second.value.tint,
        leftWord: first.value.word,
        rightWord: second.value.word
      )
    }
  }

  /// The feature whose ear is at `x`, in a view `width` wide with the cutout in the middle; nil on the cutout itself.
  public func feature(atX x: CGFloat, width: CGFloat, notchWidth: CGFloat) -> FeatureID? {
    let side = (width - notchWidth) / 2
    if x < side { return leftFeature }
    if x > width - side { return rightFeature }
    return nil
  }

  /// The color to flash in when some indicator's `flash` grew past the number last seen for its feature; nil when
  /// none did. `seen` keeps the numbers of removed indicators too, so one that comes back with an old number does not
  /// flash.
  public static func flash(_ indicators: [FeatureID: NotchIndicator], seen: inout [FeatureID: Int]) -> ColorValue? {
    var color: ColorValue?
    for (id, indicator) in indicators.sorted(by: { $0.key < $1.key }) {
      if color == nil, indicator.flash > seen[id, default: 0] {
        color = indicator.flashColor
      }
      seen[id] = indicator.flash
    }
    return color
  }

  /// The flash color of an alarm the user has not seen: an indicator's `alarm` other than the one last seen for its
  /// feature. nil when there is none.
  public static func unseenAlarm(_ indicators: [FeatureID: NotchIndicator], seen: [FeatureID: Int]) -> ColorValue? {
    indicators
      .sorted { $0.key < $1.key }
      .first { id, indicator in indicator.alarm.map { $0 != seen[id] } ?? false }?
      .value.flashColor
  }

  /// Counts the alarms showing now as seen.
  public static func seeAlarms(_ indicators: [FeatureID: NotchIndicator], seen: inout [FeatureID: Int]) {
    for (id, indicator) in indicators {
      if let alarm = indicator.alarm { seen[id] = alarm }
    }
  }

  /// Text for the menu bar icon on displays without a notch, e.g. "8:42  2": each entry's word, then its texts.
  public var menuBarText: String {
    menuBarTexts.map(\.text).joined(separator: Self.menuBarGap)
  }

  /// The feature whose text is `x` after the first letter of `menuBarText`, which `width` measures; nil before that. The
  /// gap after a text goes with it, and all that follows the last one too.
  public func feature(inMenuBarAt x: CGFloat, width: (String) -> CGFloat) -> FeatureID? {
    guard x >= 0 else { return nil }
    let texts = menuBarTexts
    let index = texts.indices.first { x < width(texts[...$0].map { $0.text + Self.menuBarGap }.joined()) }
    return (index.map { texts[$0] } ?? texts.last)?.feature
  }

  private static let menuBarGap = "  "

  private var menuBarTexts: [(feature: FeatureID?, text: String)] {
    [(leftFeature, leftWord, left), (rightFeature, rightWord, right)].flatMap { feature, word, items in
      ([word] + items.map { if case let .text(text) = $0 { text } else { nil } }).compactMap { $0 }.map { (feature, $0) }
    }
  }
}

extension SharedReaderKey where Self == InMemoryKey<[FeatureID: NotchIndicator]>.Default {
  /// What features show in the closed notch, keyed by feature id. A feature writes only its own entry,
  /// from its reducer: `state.$indicators.withLock { $0[Self.id] = indicator }`; `nil` removes it.
  public static var notchIndicators: Self {
    Self[.inMemory("notchIndicators"), default: [:]]
  }
}
