import Foundation

/// When something happens, on both of the feature's clocks.
struct Moment: Sendable {
  /// The wall's, which says "done at 14:05".
  var date: Date
  /// One that stands still while the Mac sleeps, which says how long a chat works or waits: under a closed lid it does
  /// neither.
  var awake: Duration
}
