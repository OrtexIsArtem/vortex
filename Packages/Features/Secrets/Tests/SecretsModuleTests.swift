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
}
