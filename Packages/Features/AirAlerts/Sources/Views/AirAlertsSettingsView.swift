import ComposableArchitecture
import SwiftUI
import VortexCore

/// Air Alerts in Settings › Features: the person's area, the notch and notifications, the city names on the map, the
/// alerts.in.ua token while the fallback is offered, and where the data comes from.
struct AirAlertsSettingsView: View {
  let store: StoreOf<AirAlertsFeature>
  @State private var isPicking = false

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      SettingsRow(title: Text("Area", bundle: .module), caption: hromadaCaption) {
        Button {
          isPicking = true
        } label: {
          Text("Choose", bundle: .module)
        }
        .buttonStyle(.quietCapsule)
        .disabled(store.regions == nil)
        .popover(isPresented: $isPicking, arrowEdge: .bottom) {
          PlacePicker(store: store) { isPicking = false }
        }
      }

      SettingsRow(
        title: Text("In the notch", bundle: .module),
        caption: Text("Shows an alert over your area next to the notch, and how long it has run.", bundle: .module),
        isOn: Binding(get: { store.settings.showsInNotch }, set: { store.send(.notchSwitched($0)) })
      )

      SettingsRow(
        title: Text("Notifications", bundle: .module),
        caption: Text("When an alert over your area starts, and when it ends.", bundle: .module),
        isOn: Binding(get: { store.settings.notifies }, set: { store.send(.notificationsSwitched($0)) })
      )

      if store.settings.notifies {
        PermissionRows(
          AirAlertsModule.permissionNeeds,
          statuses: store.permissionStatuses,
          turnOn: { store.send(.turnOnTapped($0)) },
          restart: { store.send(.restartTapped) }
        )
      }

      SettingsRow(
        title: Text("City names on the map", bundle: .module),
        caption: Text("Kyiv and the oblast centres, on the map in the tab and in the Map widget at 4×2.", bundle: .module),
        isOn: Binding(get: { store.settings.showsCityNames }, set: { store.send(.cityNamesSwitched($0)) })
      )

      if store.offersFallback {
        TokenRow(store: store)
        #if DEBUG
          SettingsRow(
            title: Text(verbatim: "Use alerts.in.ua"),
            caption: Text(verbatim: "Debug builds only: alerts.in.ua serves, whatever siren.pp.ua does, while a token is saved."),
            isOn: Binding(get: { store.forcesFallback }, set: { store.send(.forceFallbackSwitched($0)) })
          )
        #endif
      }

      SettingsRow(
        title: Text("Alerts", bundle: .module),
        caption: Text("The official Ukraine Alarm data, through siren.pp.ua.", bundle: .module)
      ) {
        openButton(AirAlertsFeature.sirenURL)
      }

      SettingsRow(
        title: Text("Map", bundle: .module),
        caption: Text("COD-AB Ukraine by Kartographia and OCHA, CC BY 3.0 IGO.", bundle: .module)
      ) {
        openButton(AirAlertsFeature.mapDataURL)
      }
    }
    .toggleStyle(.vortex)
    .onAppear { store.send(.settingsShown) }
    .showsAlerts(store)
  }

  private var hromadaCaption: Text {
    if let hromada = store.hromada {
      Text(verbatim: hromada.shownName)
    } else if store.hromadaIsGone {
      Text("The list of regions no longer has your area. Choose it again.", bundle: .module)
    } else {
      Text("Not chosen yet", bundle: .module)
    }
  }

  private func openButton(_ url: URL) -> some View {
    Button {
      store.send(.linkTapped(url))
    } label: {
      Text("Open", bundle: .module)
    }
    .buttonStyle(.quietCapsule)
    .help(Text(verbatim: url.absoluteString))
  }
}

/// The alerts.in.ua token's row: what it does, and Save, Remove, "Get a token" or "Try again". In the settings, and over
/// the tab while siren.pp.ua isn't answering and a token would let alerts.in.ua stand in.
struct TokenRow: View {
  let store: StoreOf<AirAlertsFeature>
  /// The token as it is typed, until Save hands it to the keychain.
  @State private var token = ""

  var body: some View {
    SettingsRow(title: Text("alerts.in.ua token", bundle: .module), caption: caption) {
      // Its buttons keep to one line, «Отримати токен» too: the caption wraps instead.
      control.fixedSize()
    }
  }

  private var caption: Text {
    switch store.tokenProblem {
    case .unreadable?:
      Text("Vortex couldn't read the token from the keychain.", bundle: .module)
    case .refused?:
      Text("alerts.in.ua refused the token. Check it, or ask for a new one.", bundle: .module)
    case nil:
      store.token == nil
        ? Text("Optional: with your own token, alerts.in.ua stands in while siren.pp.ua doesn't answer. It stays in the keychain.", bundle: .module)
        : Text("Saved in the keychain. alerts.in.ua stands in while siren.pp.ua doesn't answer.", bundle: .module)
    }
  }

  @ViewBuilder
  private var control: some View {
    if store.tokenProblem == .unreadable {
      Button {
        store.send(.tryTokenAgainTapped)
      } label: {
        Text("Try again", bundle: .module)
      }
      .buttonStyle(.quietCapsule)
    } else if store.token != nil {
      Button {
        store.send(.tokenRemoveTapped)
      } label: {
        Text("Remove", bundle: .module)
      }
      .buttonStyle(.quietCapsule)
    } else {
      HStack(spacing: 8) {
        SecureField(text: $token) {
          Text("Token", bundle: .module)
        }
        .textFieldStyle(.plain)
        .font(.system(size: 12.5))
        .padding(.horizontal, 10)
        .frame(width: 150, height: 28)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(VortexColor.raised))
        .onSubmit(save)
        if token.isEmpty {
          Button {
            store.send(.linkTapped(AirAlertsFeature.tokenRequestURL))
          } label: {
            Text("Get a token", bundle: .module)
          }
          .buttonStyle(.quietCapsule)
          .help(Text(verbatim: AirAlertsFeature.tokenRequestURL.absoluteString))
        } else {
          Button(action: save) {
            Text("Save", bundle: .module)
          }
          .buttonStyle(.quietCapsule)
        }
      }
    }
  }

  private func save() {
    store.send(.tokenSaveTapped(token))
    token = ""
  }
}
