#if DEBUG
  import Foundation
  import VortexCore

  extension FeatureDescriptor {
    /// A feature that goes online and is made for one country, for the previews of what the shell shows of such a
    /// feature: in the catalog, on its page and in Settings › Features.
    static let onlinePreview = FeatureDescriptor(
      id: "weather",
      title: verbatim("Weather"),
      symbol: "cloud.sun",
      permissionNeeds: [
        PermissionNeed(.notifications, reason: verbatim("Tells you before it rains, if you turn that on."), isOptional: true),
      ],
      internetAccess: InternetAccess(
        hosts: [
          InternetAccess.Host(name: "api.weather.example"),
          InternetAccess.Host(name: "backup.weather.example", note: verbatim("only if you add your own key")),
        ],
        reason: verbatim("Checks the forecast every 15 minutes.")
      ),
      summary: verbatim("The forecast for your town, by the hour."),
      details: verbatim("Today's and tomorrow's forecast for the town you choose, with a widget for Home."),
      author: "Vortex",
      isBeta: true,
      country: Country(code: "UA", timeZones: ["Europe/Kyiv", "Europe/Kiev"], label: verbatim("For Ukraine"))
    )
  }

  /// Preview text as it is: no key for the Shell's String Catalog, which Xcode would take from a literal.
  private func verbatim(_ text: String) -> LocalizedStringResource {
    LocalizedStringResource(String.LocalizationValue(text))
  }
#endif
