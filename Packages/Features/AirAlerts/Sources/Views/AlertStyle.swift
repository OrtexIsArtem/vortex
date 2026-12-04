import SwiftUI
import VortexCore

extension AirLevel {
  /// The official map's colours, the one exception to Vortex's monochrome: yellow for drones, red for missiles, a darker
  /// red for an alert of a day or more. The notch tints its megaphone with them.
  var colorValue: ColorValue {
    switch self {
    case .yellow: ColorValue(hex: 0xFFC200)
    case .red: ColorValue(hex: 0xD45B50)
    case .longRunning: ColorValue(hex: 0x7E2B25)
    }
  }

  var color: Color { colorValue.color }

  /// "Red level": in a notification, and in the hromada's status.
  var name: String {
    switch self {
    case .red: String(localized: "Red level", bundle: .module)
    case .yellow: String(localized: "Yellow level", bundle: .module)
    case .longRunning: String(localized: "A day or more", bundle: .module)
    }
  }
}

extension Locale {
  /// The language Vortex speaks, for text made outside a view, as the notch's.
  static let vortex = Locale(identifier: Bundle.module.preferredLocalizations.first ?? "en")
  /// Vortex speaks Ukrainian: places show the names their sources write.
  static let speaksUkrainian = Bundle.module.preferredLocalizations.first == "uk"
}

extension Alert.Kind {
  var label: Text {
    switch self {
    case .air: Text("Air alert", bundle: .module)
    case .artillery: Text("Artillery threat", bundle: .module)
    case .urbanFights: Text("Street fighting threat", bundle: .module)
    case .chemical: Text("Chemical threat", bundle: .module)
    case .nuclear: Text("Radiation threat", bundle: .module)
    case .unknown: Text("Other alert", bundle: .module)
    }
  }
}

extension Region {
  /// In the language Vortex speaks: the Ukrainian name in Ukrainian, the English one otherwise.
  var shownName: String {
    Locale.speaksUkrainian ? name : englishName
  }
}

extension Region.Kind {
  /// An oblast's or a raion's status, and its notification's title, while an air alert is over a part of it and not
  /// all: "Alert in part of the oblast".
  var partialAlert: String {
    self == .raion
      ? String(localized: "Alert in part of the raion", bundle: .module)
      : String(localized: "Alert in part of the oblast", bundle: .module)
  }
}

extension RegionTree {
  /// The places above a place, as the picker writes them under its name and the tab under the person's: a hromada's
  /// raion and oblast, "Chernihivskyi raion, Chernihivska oblast", a raion's oblast, and Kharkiv's and Zaporizhzhia's,
  /// which the tree keeps at the top, the raion and oblast they lie in (`cities`); nil for an oblast.
  func shownParents(of place: RegionID) -> String? {
    let above = Self.cities[place].map { lineage(of: $0) } ?? Array(lineage(of: place).dropFirst())
    let parents = above.compactMap { regions[$0]?.shownName }
    return parents.isEmpty ? nil : parents.joined(separator: ", ")
  }
}

extension [Region] {
  /// Where alerts started, in a notification: the first place, "Buchanskyi raion", and how many more, "Buchanskyi raion
  /// and 2 more"; nil for none.
  var shownNames: String? {
    guard let first = first?.shownName else { return nil }
    return count == 1 ? first : String(localized: "\(first) and \(count - 1) more", bundle: .module)
  }
}

extension UkraineMap.Capital {
  /// In the language Vortex speaks, as a region's name.
  var shownName: String {
    Locale.speaksUkrainian ? name : englishName
  }
}

/// The megaphone in a circle of the alert's colour, as the official app draws it; grey without an alert, and a question
/// mark when nothing is known.
struct AlertIcon: View {
  let state: AreaState
  var size: CGFloat = 32

  var body: some View {
    ZStack {
      Circle().fill(state.level?.color ?? VortexColor.track)
      Image(systemName: state == .unknown ? "questionmark" : "megaphone.fill")
        .font(.system(size: size * 0.42, weight: .semibold))
        .foregroundStyle(glyph)
    }
    .frame(width: size, height: size)
    .accessibilityHidden(true)
  }

  /// Dark on yellow and red, light on the darker red, quiet on grey.
  private var glyph: Color {
    switch state.level {
    case .yellow?, .red?: Color.black.opacity(0.75)
    case .longRunning?: Color.white.opacity(0.85)
    case nil: VortexColor.secondaryText
    }
  }
}

extension PlaceStatus {
  /// "Air alert", over a part of an oblast or a raion "Alert in part of the oblast", "No alert" or "No data".
  func title(of kind: Region.Kind) -> Text {
    switch air {
    case .alert: Text("Air alert", bundle: .module)
    case .partial: Text(verbatim: kind.partialAlert)
    case .calm: Text("No alert", bundle: .module)
    case .unknown: Text("No data", bundle: .module)
    }
  }

  /// The status's last line, and what it shortens to where room runs short: the level and how long it has run, "Red
  /// level · 1 hr 12 min", over all of the place or a part, with "as last known" when the data is delayed, after the
  /// duration or, `isShort` as on Small, in its place; then the level alone. Empty without an alert.
  func details(reading: Freshness.Reading, now: Date, isShort: Bool = false) -> [String] {
    guard let level = air.level else { return [] }
    var line = [level.name]
    if let since, level != .longRunning, !(isShort && reading == .delayed) {
      line.append(Duration.since(since, now: now).alertText)
    }
    if reading == .delayed {
      line.append(String(localized: "as last known", bundle: .module))
    }
    return line.count == 1 ? line : [line.joined(separator: " · "), level.name]
  }
}

extension Duration {
  /// The time from `date` to `now`, never below zero.
  static func since(_ date: Date, now: Date) -> Duration {
    .seconds(max(0, now.timeIntervalSince(date)))
  }

  /// How long an alert has run, in the language Vortex speaks: "1 hr 12 min", «1 год 12 хв»; a day or more, "24 hr+".
  /// The one way the card, the list and the notch write it, so an hour reads alike everywhere, whatever the Mac's
  /// region ("hrs" in en_UA).
  var alertText: String {
    let style = Self.style([.hours, .minutes], count: 2)
    let day = Duration.seconds(Alert.longRunningAfter)
    return self < day ? written(style) : day.written(style) + "+"
  }

  /// How long ago, or for how long, in its largest unit and the same words: "45 sec", «45 с»; "2 min", «2 хв».
  var ageText: String {
    written(Self.style([.hours, .minutes, .seconds], count: 1))
  }

  /// The one style of every span the feature writes.
  private static func style(_ units: Set<UnitsFormatStyle.Unit>, count: Int) -> UnitsFormatStyle {
    UnitsFormatStyle(allowedUnits: units, width: .condensedAbbreviated, maximumUnitCount: count).locale(.vortex)
  }

  /// The span in that style, each number held to its unit by a non-breaking space, so a line never ends between them:
  /// «1 / год 12 хв» on a Small widget.
  private func written(_ style: UnitsFormatStyle) -> String {
    formatted(style).replacing(/(\d) (?=\p{L})/) { "\($0.1)\u{A0}" }
  }
}
