import Foundation
import VortexCore
import VortexPlatform

/// The onboarding's configuration, in one place.
enum OnboardingConfig {
  /// Permissions Vortex can't be used without. One counts only while an enabled feature or the shell needs it.
  /// None for now; QA mode may change the shell's copy per run, `ShellFeature.State.requiredPermissions`.
  static let requiredPermissions: Set<Permission> = []

  /// Release builds apply "Open at login" when the user leaves Basics, and so do QA runs with release behavior; debug
  /// builds never register themselves.
  static var appliesLoginItem: Bool {
    #if DEBUG
      QA.releaseBehavior
    #else
      true
    #endif
  }
}

/// The permissions Vortex needs now and why: what the enabled features and utilities declare, as keyboard cleaning
/// declares Accessibility.
struct PermissionCatalog: Equatable, Sendable {
  struct Need: Equatable, Sendable {
    /// The feature or utility that needs it.
    var feature: FeatureID
    var reason: LocalizedStringResource
    /// See `PermissionNeed.isOptional`.
    var isOptional: Bool
  }

  struct Entry: Equatable, Sendable {
    var permission: Permission
    /// Every feature that needs it, in sidebar order.
    var needs: [Need]
    /// Configured as required, and needed by a feature for which it isn't optional.
    var isRequired: Bool

    var reasons: [LocalizedStringResource] { needs.map(\.reason) }
    /// Every feature that needs it needs it only for something the user turns on: the onboarding never asks for it.
    var isOptional: Bool { needs.allSatisfy(\.isOptional) }
  }

  /// One entry for each permission something needs, optional ones too, in the order of `Permission.allCases`:
  /// notifications, Accessibility, Screen Recording, the pasteboard.
  var entries: [Entry]

  /// The entries the onboarding asks for: all but the optional ones, which a feature asks for as the user turns on what
  /// needs them.
  var asked: [Entry] { entries.filter { !$0.isOptional } }

  /// `features`: the enabled ones, in sidebar order. `required`: the configured set, `OnboardingConfig`.
  init(features: [FeatureDescriptor], required: Set<Permission>) {
    let needs = features.flatMap { feature in
      feature.permissionNeeds.map { need in
        (permission: need.permission, need: Need(feature: feature.id, reason: need.reason, isOptional: need.isOptional))
      }
    }
    entries = Permission.allCases.compactMap { permission in
      let needs = needs.filter { $0.permission == permission }.map(\.need)
      guard !needs.isEmpty else { return nil }
      let isRequired = required.contains(permission) && !needs.allSatisfy(\.isOptional)
      return Entry(permission: permission, needs: needs, isRequired: isRequired)
    }
  }

  func entry(for permission: Permission) -> Entry? {
    entries.first { $0.permission == permission }
  }

  /// The required permissions macOS says are off, in the catalog's order. A status not read yet doesn't count, nor does
  /// `notNeeded`; `grantedAfterRestart` counts as on.
  func missingRequired(_ statuses: [Permission: PermissionStatus]) -> [Permission] {
    entries.filter { $0.isRequired && statuses[$0.permission] == .notGranted }.map(\.permission)
  }
}
