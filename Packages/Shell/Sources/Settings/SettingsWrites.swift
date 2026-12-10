import Foundation
import VortexCore

/// When Vortex can quit without losing a feature's settings change.
///
/// A feature keeps its settings in DataFolder/<id>.json through swift-sharing's `.fileStorage`, which writes a change at
/// once, then holds the changes of the next second and writes the last of them when that second is up, from the main
/// queue (`FileStorageKey.save`, swift-sharing 2.10.1). Nothing writes a held change as the app quits: AppKit exits right
/// after `applicationWillTerminate`. So a quit within that second waits until it is up (`ShellController.shouldTerminate`).
enum SettingsWrites {
  /// How long after a feature's settings file was written a change may still be held: swift-sharing's second, the
  /// tenth of it the main queue may run it late, and room to spare.
  static let holdTime: TimeInterval = 1.25

  /// How much longer a quit asked for at `now` waits, given when a feature's settings file was last written; nil when it
  /// may quit at once. Never longer than `holdTime`, even for a write dated after `now`, as after the clock went back.
  static func wait(lastWrite: Date?, now: Date) -> TimeInterval? {
    guard let lastWrite else { return nil }
    let wait = min(holdTime - now.timeIntervalSince(lastWrite), holdTime)
    return wait > 0 ? wait : nil
  }

  /// When a feature's settings file was last written: the newest modification date of the features' `<id>.json` in
  /// `folder`; nil when none is there.
  static func lastWrite(features: [FeatureID], in folder: URL) -> Date? {
    features.compactMap { id in
      try? folder.appending(path: "\(id).json").resourceValues(forKeys: [.contentModificationDateKey])
        .contentModificationDate
    }
    .max()
  }
}
