import AppKit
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

/// A quit within the hold waits until it is over, whichever quits come meanwhile and in whatever order: Vortex's answers
/// to AppKit until then (`ShellController.shouldTerminate`).
///
/// - Vortex's own quit is asked for from the main queue, where the held change is written: AppKit would keep it waiting
///   while it waits for a later answer, so the quit is cancelled, and asked for again when the wait is over.
/// - Another app's quit, whose sender waits for the answer, is answered then. AppKit asks for no other quit meanwhile,
///   and a terminate would end Vortex at once, before the write: Vortex's own quits leave the quit to it
///   (`holdsOwnQuits`, which the shell gives Platform's `OwnQuit`).
struct HeldQuit {
  /// Another app's quit waits for the answer, which comes when the wait is over.
  private(set) var answersLater = false
  /// The wait is over: every quit goes ahead.
  private(set) var isOver = false

  /// Vortex's own quits leave the quit to another app's, which waits for its answer.
  var holdsOwnQuits: Bool {
    answersLater && !isOver
  }

  /// The answer to a quit asked for now.
  mutating func answer(isAppleEvent: Bool) -> NSApplication.TerminateReply {
    if isOver { return .terminateNow }
    guard isAppleEvent else { return .terminateCancel }
    answersLater = true
    return .terminateLater
  }

  /// The wait is over: another app's quit is answered, or else Vortex's own is asked for again.
  mutating func end() {
    isOver = true
  }
}
