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
      SettingsRow(title: Text("Finished tasks", bundle: .module)) {
        Picker(selection: Binding(get: { store.settings.finishedTasks }, set: { store.send(.finishedTasksChosen($0)) })) {
          ForEach(AgentsSettings.FinishedTasks.allCases, id: \.self) { tasks in
            tasks.title.tag(tasks)
          }
        } label: {
          Text("Finished tasks", bundle: .module)
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .fixedSize()
      }
      ForEach(LimitWindow.allCases, id: \.self) { row(of: $0) }
      Group {
        Text("Visible while Claude works, and 5 more minutes.", bundle: .module)
        Text("The Claude app shows notifications of its own for the same questions. You can turn them off in its settings.", bundle: .module)
      }
      .font(.system(size: 11.5))
      .foregroundStyle(VortexColor.tertiaryText)
      .fixedSize(horizontal: false, vertical: true)
      .padding(.top, 12)
    }
    .toggleStyle(.vortex)
  }

  /// `5-hour limit in the notch     from 70%  (on)`
  private func row(of window: LimitWindow) -> some View {
    let limit = store.settings[window]
    return SettingsRow(title: window.title) {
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
    case .fiveHour: Text("5-hour limit in the notch", bundle: .module)
    case .week: Text("Weekly limit in the notch", bundle: .module)
    }
  }
}

extension AgentsSettings.FinishedTasks {
  fileprivate var title: Text {
    switch self {
    case .overAMinute: Text("Over a minute", bundle: .module)
    case .all: Text("All", bundle: .module)
    case .none: Text("None", bundle: .module)
    }
  }
}
