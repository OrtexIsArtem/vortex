# Contracts

## Provides
- `SecretsModule`: id `secrets`, tab, settings; `setEnabled` loads the keys, then starts the MCP server, and stops it.
- The catalog's description: one line, details, author; not Recommended; `hasOnboardingStep` (connecting Claude Code, on its catalog page until done); `companion`, the same as Agents' but without a command's places: whoever has Claude Code needn't have keys for it, so nothing checks Keys by itself; `eraseNote`; `eraseData()` deletes every key's value and the MCP token from the keychain and runs `claude mcp remove --scope user vortex` with the `claude` Connect runs, its failure ignored.
- An MCP server at http://127.0.0.1:<port>/mcp (Streamable HTTP, JSON answers, no stream of server messages), for clients with the bearer token; requests from a web page (another site's Origin or Host) are refused, both checked on the headers before any body is read. Tools: `keys`, `run`. An unknown session id is taken as a new session; `notifications/cancelled` and a closed connection cancel a waiting call.
- Its entry in `@Shared(.notchCards)`: a card for each request that waits, written in one place, from those requests alone.
- `makeOnboardingStep()`: the step "Keys"; `connect()`, which the shell calls as Keys are added (`CompanionModule`); `@Shared(.onboardingStepsDone)` has `secrets` while it is done.
- QA mode: `keys press=connect|copyCommand|getClaudeCode`, and the `keys` state section (the step's status, never the token or the command).
- Debug builds outside QA mode: distributed notifications `…debug.secretsAdd`, `…secretsDeny`, `…secretsState` (see SecretsModule); a QA run (VortexPlatform's `QA`) listens to none. None approves a request: "Allow" is pressed by a person, in every build.

## Uses
- VortexCore: `CompanionModule`, `Leftover` (what stays in Claude Code as Keys are removed), `DataFolder`, `database`, `databaseIsOnDisk`, `@Shared(.fileStorage)`, `NotchCard` and `NotchCardClient` (what is pressed on its cards), `NotchCard.Box.wordForWord` and `canShow` (what a card shows whole), design system.
- VortexPlatform: `FileClient.open` for claude.com/claude-code, `ClaudeCodeClient` (which `claude` there is, and its commands that connect Keys).
- VortexPlatform: `KeychainClient` (values, token), `CommandClient` (what Claude runs with a key, in the user's shell with the terminal's environment), `PasteboardClient` (copies, concealed where secret).
- The network (Network.framework), which `make check` allows here only in MCP/MCPServer.swift and its test, by exact path, for the server on the loopback; VortexPlatform's `HTTPRequest` and `HTTPResponse` read and write its HTTP.
