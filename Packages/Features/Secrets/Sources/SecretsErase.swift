import ComposableArchitecture
import Foundation
import VortexPlatform

extension SecretsFeature {
  /// What Keys keeps outside the data folder, erased by Erase Data: every key's value and the MCP token in the
  /// keychain, and Claude Code's entry for the server. Claude Code missing, slow or failing changes nothing here.
  static func eraseOutsideTheDataFolder() async {
    @Dependency(\.keychainClient) var keychain
    @Dependency(\.claudeCodeClient) var claudeCode
    @Dependency(\.commandClient) var commands
    for account in await keychain.accounts(keychainService) {
      await keychain.delete(keychainService, account)
    }
    await keychain.delete(serverService, tokenAccount)
    // The one Connect used.
    guard let claude = await claudeCode.copies().first else { return }
    _ = try? await commands.run("\(ClaudeFinder.shellQuoted(claude.path)) mcp remove --scope user vortex", nil, [:], .seconds(5))
  }
}
