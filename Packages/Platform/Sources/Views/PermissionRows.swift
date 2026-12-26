import ComposableArchitecture
import SwiftUI
import VortexCore

/// A feature's settings rows for the permissions it needs, one per permission that isn't working yet:
/// - off: the title with a warning, the reason, and "Turn on", which opens the shell's page;
/// - granted for the next launch: "Works after restart" and "Restart Vortex", without yellow.
///
/// The feature only names its needs: the rows follow what macOS says, read again as they appear, and do what their
/// buttons say.
public struct PermissionRows: View {
  private let needs: [PermissionNeed]
  @SharedReader(.permissionStatuses) private var statuses
  @Dependency(\.permissionPage) private var page
  @Dependency(\.permissionsClient) private var permissions
  @Dependency(\.systemClient) private var system

  /// While the switch of an optional need is off, give no needs rather than leave the rows out: they read again as the page
  /// appears, and whether the switch opens the permission's page goes by what was read.
  public init(_ needs: [PermissionNeed]) {
    self.needs = needs
  }

  public var body: some View {
    // A stack appears without a row too. Notifications send no signal when they change, and the window may have stayed
    // open meanwhile.
    VStack(spacing: 0) {
      ForEach(needs, id: \.permission) { need in
        if let mark = PermissionMark(statuses[need.permission]) {
          SettingsRow(title: need.title(mark), caption: need.caption(mark)) {
            PermissionButton(need.permission, mark: mark) { permission in
              Task { await page.open(permission) }
            } restart: {
              Task { await system.relaunch() }
            }
          }
          .permissionHelp(need, mark)
        }
      }
    }
    .task { await permissions.refresh() }
  }
}
