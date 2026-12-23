# Contracts

## Provides
- `SecretsModule`: id `secrets`, tab, settings; `setEnabled` loads the keys, then starts the MCP server, and stops it.
- The catalog's description: one line, details, author; not Recommended; `hasOnboardingStep` (the onboarding's page "Keys", which connects Claude Code, also shown on its catalog page until done); `eraseNote`; `eraseData()` deletes every key's value and the MCP token from the keychain and runs `claude mcp remove --scope user vortex` with the `claude` Connect finds, its failure ignored.
- An MCP server at http://127.0.0.1:<port>/mcp (Streamable HTTP, JSON answers, no stream of server messages), for clients with the bearer token; requests from a web page (another site's Origin or Host) are refused, both checked on the headers before any body is read. Tools: `keys`, `run`. An unknown session id is taken as a new session; `notifications/cancelled` and a closed connection cancel a waiting call.
- Its entry in `@Shared(.notchCards)`: a card for each request that waits, written in one place, from those requests alone.
- `makeOnboardingStep()`: the page "Keys"; it inserts `secrets` into `@Shared(.onboardingStepsDone)` once done.
- QA mode: `keys press=connect|connectAgain|copyCommand|getClaudeCode`, and the `keys` state section (the step's status, never the token or the command).
- Debug builds outside QA mode: distributed notifications `…debug.secretsAdd`, `…secretsDeny`, `…secretsState` (see SecretsModule); a QA run (VortexPlatform's `QA`) listens to none. None approves a request: "Allow" is pressed by a person, in every build.

## Uses
- VortexCore: `FeatureModule`, `DataFolder`, `database`, `databaseIsOnDisk`, `@Shared(.fileStorage)`, `NotchCard` and `NotchCardClient` (what is pressed on its cards), `NotchCard.Box.wordForWord` and `canShow` (what a card shows whole), design system.
- VortexPlatform: `FileClient.open` for claude.com/claude-code, `ClaudeFinder` to find the `claude` it runs.
- VortexPlatform: `KeychainClient` (values, token), `CommandClient` (the user's shell with the terminal's environment), `PasteboardClient` (copies, concealed where secret).
- The network (Network.framework), which `make check` allows here only in MCP/MCPServer.swift and its test, by exact path, for the server on the loopback; VortexPlatform's `HTTPRequest` and `HTTPResponse` read and write its HTTP.
