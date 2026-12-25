import AppKit
import SwiftUI
import VortexCore

extension EnvironmentValues {
  /// Whether motion should be reduced: macOS's Reduce Motion, followed as it changes. A QA run started with
  /// `--qa-reduce-motion` has it on whatever macOS says. Animations read this rather than `accessibilityReduceMotion`.
  public var reduceMotion: Bool {
    isReduceMotionForced ?? accessibilityReduceMotion
  }

  /// On in a QA run with `--qa-reduce-motion`, otherwise nil: as macOS says. A test or a QA snapshot sets it on a view to
  /// see that with Reduce Motion or without it, whatever this Mac has: GitHub's have it on.
  @Entry public var isReduceMotionForced: Bool? = ReduceMotion.isForced ? true : nil
}

/// The same for AppKit code.
public enum ReduceMotion {
  /// macOS's Reduce Motion, or the QA run's.
  @MainActor
  public static var isOn: Bool {
    isForced || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
  }

  /// A QA run started with `--qa-reduce-motion`.
  static var isForced: Bool {
    #if DEBUG
      QALaunch.current.options?.reduceMotion == true
    #else
      false
    #endif
  }
}
