import ComposableArchitecture
import SwiftUI
import VortexCore

/// Air Alerts in Settings › Features: the hromada, the notch and notifications, the alerts.in.ua token while the fallback
/// is offered, and where the data comes from.
struct AirAlertsSettingsView: View {
  let store: StoreOf<AirAlertsFeature>
  @State private var isPicking = false
  /// The token as it is typed, until Save hands it to the keychain.
  @State private var token = ""

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      SettingsRow(title: Text("Hromada", bundle: .module), caption: hromadaCaption) {
        Button {
          isPicking = true
        } label: {
          Text("Choose", bundle: .module)
        }
        .buttonStyle(.quietCapsule)
        .disabled(store.regions == nil)
        .popover(isPresented: $isPicking, arrowEdge: .bottom) {
          HromadaPicker(store: store) { isPicking = false }
        }
      }

      SettingsRow(
        title: Text("In the notch", bundle: .module),
        caption: Text("Shows an alert over your hromada next to the notch, and how long it has run.", bundle: .module),
        isOn: Binding(get: { store.settings.showsInNotch }, set: { store.send(.notchSwitched($0)) })
      )

      SettingsRow(
        title: Text("Notifications", bundle: .module),
        caption: Text("When an alert over your hromada starts, and when it ends.", bundle: .module),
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

      if store.offersFallback {
        SettingsRow(title: Text("alerts.in.ua token", bundle: .module), caption: tokenCaption) {
          tokenControl
        }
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
    } else {
      Text("Not chosen yet", bundle: .module)
    }
  }

  private var tokenCaption: Text {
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
  private var tokenControl: some View {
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
