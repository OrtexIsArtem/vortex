import ComposableArchitecture
import SwiftUI
import VortexCore

/// What the window shows over the sidebar and the tab while the countdown runs: why the Mac sleeps, in how many seconds,
/// and «Cancel», in the middle of what the notch leaves.
struct CountdownView: View {
  let store: StoreOf<KeepAwakeFeature>
  @Environment(\.notchCutout) private var notchCutout

  var body: some View {
    VStack(spacing: 0) {
      if let countdown = store.countdown {
        Image(systemName: Self.symbol(countdown.reason))
          .font(.system(size: 34))
          .foregroundStyle(VortexColor.secondaryText)
          .accessibilityHidden(true)
          .padding(.bottom, 18)
        Self.title(countdown.reason)
          .font(.system(size: 17, weight: .semibold))
        Text("Your Mac sleeps in \(countdown.secondsLeft) s", bundle: .module)
          .font(.system(size: 13))
          .monospacedDigit()
          .foregroundStyle(VortexColor.secondaryText)
          .padding(.top, 4)
        Button {
          store.send(.cancelTapped)
        } label: {
          Text("Cancel", bundle: .module)
        }
        .buttonStyle(PrimaryCapsuleButtonStyle(height: 44, fontSize: 14))
        .padding(.top, 24)
      }
    }
    .multilineTextAlignment(.center)
    .padding(.top, notchCutout?.maxY ?? 0)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(VortexColor.windowBackground)
  }

  static func symbol(_ reason: KeepAwakeFeature.Reason) -> String {
    switch reason {
    case .battery: "battery.25"
    case .heat: "thermometer.high"
    }
  }

  static func title(_ reason: KeepAwakeFeature.Reason) -> Text {
    switch reason {
    case let .battery(level): Text("Battery below \(level)%", bundle: .module)
    case .heat: Text("Your Mac is running hot", bundle: .module)
    }
  }
}
