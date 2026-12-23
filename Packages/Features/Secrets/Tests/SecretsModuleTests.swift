import Testing
import VortexCore

@testable import FeatureSecrets

@MainActor
struct SecretsModuleTests {
  /// Claude's key requests stand at the notch, which needs no permission.
  @Test
  func keysNeedNoPermission() {
    #expect(SecretsModule.descriptor.permissionNeeds.isEmpty)
  }

  /// Whoever has Claude Code needn't have keys for it: no command found on this Mac checks them by itself.
  @Test
  func keysNameNoCommandOfClaudes() {
    #expect(SecretsModule.companion?.programs.isEmpty == true)
  }
}
