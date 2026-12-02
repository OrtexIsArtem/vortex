import Testing

@testable import VortexCore

/// Where a permission shows in a feature: yellow only while off, ↻ without yellow, nothing before the first
/// read or once it works.
struct PermissionMarkTests {
  @Test
  func onlyNotGrantedIsYellowAndOnlyGrantedAfterRestartIsRestart() {
    #expect(PermissionMark(nil) == nil)
    #expect(PermissionMark(.granted) == nil)
    #expect(PermissionMark(.notNeeded) == nil)
    #expect(PermissionMark(.notGranted) == .warning)
    #expect(PermissionMark(.grantedAfterRestart) == .afterRestart)
  }

  @Test
  func theSidebarDotNamesTheFirstPermissionThatIsOff() {
    let needs = [PermissionNeed(.notifications, reason: "a"), PermissionNeed(.screenRecording, reason: "b")]
    #expect(needs.firstOff(in: [:]) == nil)
    #expect(needs.firstOff(in: [.notifications: .grantedAfterRestart, .screenRecording: .granted]) == nil)
    #expect(needs.firstOff(in: [.notifications: .granted, .screenRecording: .notGranted]) == .screenRecording)
    #expect(needs.firstOff(in: [.notifications: .notGranted, .screenRecording: .notGranted]) == .notifications)
  }

  /// A permission needed only for something the user turns on is never the one off: no dot for it, ever.
  @Test
  func anOptionalNeedIsNeverTheOneOff() {
    let optional = PermissionNeed(.notifications, reason: "a", isOptional: true)
    #expect(!PermissionNeed(.notifications, reason: "a").isOptional)
    #expect([optional].firstOff(in: [.notifications: .notGranted]) == nil)
    let needs = [optional, PermissionNeed(.screenRecording, reason: "b")]
    #expect(needs.firstOff(in: [.notifications: .notGranted, .screenRecording: .notGranted]) == .screenRecording)
  }
}
