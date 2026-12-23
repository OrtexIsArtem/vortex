import ComposableArchitecture
import SwiftUI
import VortexCore

/// Agents in Settings › Features: Claude Code, which finished tasks the notch tells of, and which limits from how much on.
struct AgentsSettingsView: View {
  let store: StoreOf<AgentsFeature>

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      ConnectView(store: store)
        .padding(.vertical, 14)
      Hairline()
      SettingsRow(
        title: Text("Say when Claude is done", bundle: .module),
        caption: Text("“Done” comes out of the notch for 3 seconds.", bundle: .module)
      ) {
        Picker(selection: Binding(get: { store.settings.finishedTasks }, set: { store.send(.finishedTasksChosen($0)) })) {
          ForEach(AgentsSettings.FinishedTasks.allCases, id: \.self) { tasks in
            tasks.title.tag(tasks)
          }
        } label: {
          Text("Say when Claude is done", bundle: .module)
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .fixedSize()
      }
      ForEach(LimitWindow.allCases, id: \.self) { row(of: $0) }
      Group {
        Text("The mark shows while Claude works, and 5 more minutes.", bundle: .module)
        Text("The Claude app shows notifications of its own for the same questions. You can turn them off in its settings.", bundle: .module)
      }
      .font(.system(size: 11.5))
      .foregroundStyle(VortexColor.tertiaryText)
      .fixedSize(horizontal: false, vertical: true)
      .padding(.top, 12)
    }
    .toggleStyle(.vortex)
  }

  /// `Warn about the 5-hour limit     from 70%  (on)`, with a line under it on what happens then.
  private func row(of window: LimitWindow) -> some View {
    let limit = store.settings[window]
    return SettingsRow(title: window.title, caption: window.caption) {
      HStack(spacing: 10) {
        Picker(selection: Binding(get: { limit.threshold }, set: { store.send(.thresholdChosen(window, $0)) })) {
          ForEach(Limit.thresholds, id: \.self) { Text("from \($0)%", bundle: .module) }
        } label: {
          window.title
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .fixedSize()
        .disabled(!limit.isOn)
        Toggle(isOn: Binding(get: { limit.isOn }, set: { store.send(.limitSwitched(window, $0)) })) { window.title }
      }
    }
  }
}

extension LimitWindow {
  fileprivate var title: Text {
    switch self {
    case .fiveHour: Text("Warn about the 5-hour limit", bundle: .module)
    case .week: Text("Warn about the weekly limit", bundle: .module)
    }
  }

  fileprivate var caption: Text {
    switch self {
    case .fiveHour: Text("Once that much is used, a mark stands beside the notch.", bundle: .module)
    case .week: Text("The same for the week.", bundle: .module)
    }
  }
}

extension AgentsSettings.FinishedTasks {
  fileprivate var title: Text {
    switch self {
    case .any: Text("Any task", bundle: .module)
    case .over1Minute: Text("Over 1 minute", bundle: .module)
    case .over5Minutes: Text("Over 5 minutes", bundle: .module)
    case .over10Minutes: Text("Over 10 minutes", bundle: .module)
    case .never: Text("Never", bundle: .module)
    }
  }
}
