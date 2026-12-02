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

  /// "Red level", for a notification.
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
}

extension Alert.Kind {
  var label: Text {
    switch self {
    case .air: Text("Air alert", bundle: .module)
    case .artillery: Text("Artillery shelling", bundle: .module)
    case .urbanFights: Text("Street fighting", bundle: .module)
    case .chemical: Text("Chemical threat", bundle: .module)
    case .nuclear: Text("Radiation threat", bundle: .module)
    case .unknown: Text("Other alert", bundle: .module)
    }
  }
}

extension Region {
  /// In the language Vortex speaks: the Ukrainian name in Ukrainian, the English one otherwise.
  var shownName: String {
    Self.speaksUkrainian ? name : englishName
  }

  private static let speaksUkrainian = Bundle.module.preferredLocalizations.first == "uk"
}

/// The megaphone in a circle of the alert's colour, as the official app draws it; grey without an alert, and a question
/// mark when nothing is known.
struct AlertIcon: View {
  let state: AreaState
  var size: CGFloat = 32

  var body: some View {
    ZStack {
      Circle().fill(level?.color ?? VortexColor.track)
      Image(systemName: state == .unknown ? "questionmark" : "megaphone.fill")
        .font(.system(size: size * 0.42, weight: .semibold))
        .foregroundStyle(glyph)
    }
    .frame(width: size, height: size)
    .accessibilityHidden(true)
  }

  private var level: AirLevel? {
    if case let .alert(level) = state { level } else { nil }
  }

  /// Dark on yellow and red, light on the darker red, quiet on grey.
  private var glyph: Color {
    switch level {
    case .yellow?, .red?: Color.black.opacity(0.75)
    case .longRunning?: Color.white.opacity(0.85)
    case nil: VortexColor.secondaryText
    }
  }
}

extension PlaceStatus {
  /// "Air alert", "No alert" or "No data".
  var title: Text {
    switch air {
    case .alert, .partial: Text("Air alert", bundle: .module)
    case .calm: Text("No alert", bundle: .module)
    case .unknown: Text("No data", bundle: .module)
    }
  }

  /// The level and how long it has run, "Red level · 1 hr 12 min", and "as last known" when the data is delayed; nil
  /// without an alert.
  func detail(reading: Freshness.Reading, now: Date) -> Text? {
    guard case let .alert(level) = air else { return nil }
    var detail = switch level {
    case .red: Text("Red level", bundle: .module)
    case .yellow: Text("Yellow level", bundle: .module)
    case .longRunning: Text("A day or more", bundle: .module)
    }
    if let since, level != .longRunning {
      detail = detail + Text(verbatim: " · ") + Text(Duration.since(since, now: now), format: .alertDuration())
    }
    if reading == .delayed {
      detail = detail + Text(verbatim: " · ") + Text("as last known", bundle: .module)
    }
    return detail
  }
}

extension Duration {
  /// The time from `date` to `now`, never below zero.
  static func since(_ date: Date, now: Date) -> Duration {
    .seconds(max(0, now.timeIntervalSince(date)))
  }
}

extension FormatStyle where Self == Duration.UnitsFormatStyle {
  /// How long an alert has run, in the app's language: "1 hr 12 min", «1 год 12 хв»; in a list, "1h 12m".
  static func alertDuration(_ width: Duration.UnitsFormatStyle.UnitWidth = .condensedAbbreviated) -> Self {
    .units(allowed: [.days, .hours, .minutes], width: width, maximumUnitCount: 2)
  }
}
