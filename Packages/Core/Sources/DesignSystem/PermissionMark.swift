import SwiftUI

/// Where a permission that a feature needs shows in that feature: nothing while it works or before the first
/// read, a yellow warning while it is off, and "Works after restart" once macOS granted it to the next launch.
public enum PermissionMark: String, Codable, Sendable {
  case warning
  case afterRestart

  /// The mark for a status; nil for granted, not needed, or unknown (no read yet: no flicker at launch).
  public init?(_ status: PermissionStatus?) {
    switch status {
    case .notGranted?: self = .warning
    case .grantedAfterRestart?: self = .afterRestart
    case .granted?, .notNeeded?, nil: return nil
    }
  }
}

extension Collection<PermissionNeed> {
  /// The first of these permissions that is off: the one a sidebar dot names. An optional one never is (`isOptional`).
  public func firstOff(in statuses: [Permission: PermissionStatus]) -> Permission? {
    first { !$0.isOptional && PermissionMark(statuses[$0.permission]) == .warning }?.permission
  }
}

// What the rows of a feature's settings (Platform's `PermissionRows`) and its page in the catalog are both made of.

extension PermissionNeed {
  /// The permission's name as a feature's rows show it, after a yellow warning while it is off.
  public func title(_ mark: PermissionMark?) -> Text {
    guard mark == .warning else { return Text(permission.title) }
    return Text(Image(systemName: "exclamationmark.triangle.fill")).foregroundStyle(VortexColor.warning)
      + Text(verbatim: " ") + Text(permission.title)
  }

  /// Why the feature needs it; "Works after restart" once macOS granted it to the next launch.
  public func caption(_ mark: PermissionMark?) -> Text {
    mark == .afterRestart ? Text("Works after restart", bundle: .module) : Text(reason)
  }
}

/// What a feature's row offers for a permission that isn't working yet: "Turn on", which opens the shell's page, or
/// "Restart Vortex" once macOS granted it to the next launch.
public struct PermissionButton: View {
  private let permission: Permission
  private let mark: PermissionMark
  private let turnOn: (Permission) -> Void
  private let restart: () -> Void

  public init(
    _ permission: Permission,
    mark: PermissionMark,
    turnOn: @escaping (Permission) -> Void,
    restart: @escaping () -> Void
  ) {
    self.permission = permission
    self.mark = mark
    self.turnOn = turnOn
    self.restart = restart
  }

  public var body: some View {
    switch mark {
    case .warning:
      Button {
        turnOn(permission)
      } label: {
        Text("Turn on", bundle: .module)
      }
      .buttonStyle(.quietCapsule)
    case .afterRestart:
      Button {
        restart()
      } label: {
        Text("Restart Vortex", bundle: .module)
      }
      .buttonStyle(.quietCapsule)
    }
  }
}

extension View {
  /// A permission's row says "Notifications are off" as its tooltip while the permission is off.
  @ViewBuilder
  public func permissionHelp(_ need: PermissionNeed, _ mark: PermissionMark?) -> some View {
    if mark == .warning {
      help(Text(need.permission.offLabel))
    } else {
      self
    }
  }
}
