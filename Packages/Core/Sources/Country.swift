import Foundation

/// The country a feature is made for, as it declares it (`FeatureModule.country`): plain data the shell reads. On a Mac
/// in that country, by macOS's region or the Mac's time zone, the onboarding's Features page offers the feature first,
/// under `label`, checked on a first run; the catalog shows `label` as a badge.
public struct Country: Equatable, Sendable {
  /// The country's code, as macOS's region gives it (ISO 3166-1, in capitals): "UA".
  public var code: String
  /// The country's time zones, old names too, as "Europe/Kyiv" and "Europe/Kiev": a Mac set to one is in the country
  /// whatever its region.
  public var timeZones: [String]
  /// A short label from the feature's own bundle: "For Ukraine".
  public var label: LocalizedStringResource

  public init(code: String, timeZones: [String], label: LocalizedStringResource) {
    self.code = code
    self.timeZones = timeZones
    self.label = label
  }
}
