import ComposableArchitecture
import Foundation
import VortexPlatform

extension SecretsFeature {
  /// What Keys keeps outside the data folder, erased by Erase Data: every key's value and the MCP token in the
  /// keychain, and Claude Code's entry for the server. Claude Code missing, slow or failing changes nothing here.
  static func eraseOutsideTheDataFolder() async {
    @Dependency(\.keychainClient) var keychain
    for account in await keychain.accounts(keychainService) {
      await keychain.delete(keychainService, account)
    }
    await keychain.delete(serverService, tokenAccount)
    _ = await leaveClaudeCode()
  }

  /// Claude Code forgets the server; false if it still knows it, or doesn't say. Without Claude Code nobody does.
  static func leaveClaudeCode() async -> Bool {
    @Dependency(\.claudeCodeClient) var claudeCode
    // The one Connect used.
    guard let claude = await claudeCode.copies().first else { return true }
    _ = await claudeCode.run(claude, .removeServer(MCPProtocol.serverName))
    guard let look = await claudeCode.run(claude, .server(MCPProtocol.serverName)) else { return false }
    return look.exitCode != 0
  }
}
