# Behavior

## Keys
- «+» opens the form: the value first (pasted, hidden; the eye shows it, to check what was pasted, until the window closes), the name Claude writes as {{name}}, a note for Claude and how long the key lives: 1 hour, until the end of the day, or for good (the default).
- What the key is shows as soon as it is pasted, told by how the value starts: PostgreSQL, MySQL, MongoDB, Redis, GitHub, Anthropic, OpenAI, Slack, AWS, Stripe, JWT, private key, link, or a token or password.
- A name left empty is the kind's («postgres», «github»…), numbered when taken; a name has Latin letters, digits, dots, dashes and underscores, no spaces, and is unique in any case.
- A row shows the kind, how long the key lives ("for good", "until 18:40") and when a command last ran with it, and the note.
- On hover: "Copy the name" copies «name (Vortex)», enough for Claude, which learns the keys from Vortex; the eye shows the value under the row for 20 s, with "Copy", until the window closes or another tab shows; the bin deletes the key.
- Showing a value asks for no Touch ID: on an unlocked Mac it could be had through Claude anyway. What keeps it safe is that Claude never gets it and asks first in each session.
- A copied value and the connect command are marked concealed, so clipboard histories, Vortex's own too, leave them out.
- Deleting shows "Key deleted · Undo" for 5 s; a new change makes the deletion final.
- A key whose time is up deletes itself, also while Vortex was closed (at the next launch).

## Claude
- Until Vortex was added to Claude Code, or Claude Code has connected once, and again after a new port, the tab shows how: one command that removes an earlier `vortex` and adds this one with `--scope user`, copied whole with "Copy"; its token is not shown.
- Claude gets two tools: `keys` lists names, kinds, notes and expiry, never values; `run` runs a shell command with {{name}} where a value goes.
- The command runs in the user's shell with the environment their terminal has, `.zshrc` included (only the login profile if the shell doesn't answer in 10 s), in the folder Claude gives (none, or an empty path: the home folder), with no input; it is stopped after 60 s unless Claude asks for up to 180, with everything it started.
- Only what the terminal's shell exports carries over, not its aliases, functions or options; the shell is asked again after a startup file changes (also through a link, or under ZDOTDIR), after 10 minutes, or after a command isn't found.
- A value goes in as a shell variable, so it is never part of the command's text; the output comes back with every value replaced by {{name}}, also as tools print it by accident: URL-encoded the usual ways, in base64, escaped in JSON, and a connection URL's password alone or as an HTTP Basic header. A part of a value, or one encoded on purpose, is not caught.
- A command not found (exit code 127) comes back with a hint for Claude.
- While a command runs, other programs of the user can see a value: in the tool's arguments (`psql "{{db}}"`) and in the environment of tools not from Apple. The approval stops programs that use the MCP token, not ones watching processes.
- A name Claude writes that no key has gets an error listing the keys there are.
- The first use of a key in a Claude session waits for "Allow". A card at the notch asks "Use the key prod-db?", with who asks, the folder it runs in and the whole command in a frame; the shell decides when it comes out (Shell's cards.md). The tab shows the same request word for word, scrolling past a few lines with a fade and the words "Scroll to read it all".
- Once the requests in the tab change, none of them takes a click for half a second: as one goes, the next slides under the pointer, and a click meant for the first would answer it.
- Only "Allow", pressed on that card or in the tab, lets the key be used, and on the card only once the end of the command was in sight. Without it nothing runs, however a request ends.
- What a card can't show whole isn't asked: a command of over 200 lines or 20,000 characters, its folder counted, or with letters written from right to left. Claude hears why. What draws nothing is written out, as `⟨U+202E⟩`.
- Allowed, the key works for the rest of that session without asking, also for what waits in it already and needs no other key; "Deny", or no answer in 90 s, gives Claude an error that says so. Waiting and running stay under the 5 minutes Claude Code waits for an answer.
- A card hidden for good says neither: the request waits in the tab until its 90 s are over.
- Claude giving a request up (Esc, or closing its connection) takes it away from the notch and the tab; a command it gave up is stopped. Either way Claude gets «Cancelled.».
- After Vortex restarts, Claude Code's session goes on as a new one: its keys are asked for again, and it needs no reconnecting. It is named Claude Code, as its own name went with the old one.
- Vortex does not decide what Claude may do with a key: Claude is told to ask the user before changing data.
- Turning the feature off, or a new port, ends every session and the requests waiting in them, and stops the commands still running (Claude gets «Cancelled.»); so does Vortex quitting.
- Vortex keeps no log of uses: Claude Code shows every command in its own history, and a key shows when a command last ran with it (a command stopped while running counts).

## The step that connects Claude Code
- As Keys are added, in the onboarding or in the catalog, the shell connects them to Claude Code by itself: that waits while the server starts, then does what the button does. Where it couldn't, the onboarding's page (Shell's onboarding.md) says why: "Claude Code isn't installed", the line with the exit code, or "Claude can't reach the keys" where the server doesn't run.
- The feature's catalog page shows the step until it is done, all of it above the window's edge: why it didn't work, if it didn't, over "Try again"; the button reads "Connect Claude Code" for who hasn't tried, as with Keys from an older version. What Keys are for the page says itself.
- The button is enabled only while the server listens, and hidden when it failed to start: the step then shows the Keys card's "Claude can't reach the keys" with the port, the reason ("Port 47823 is taken", or "An unexpected error occurred": the system's own words go only to the log) and "Pick another port in Settings › Features › Keys".
- Without the MCP token (the keychain refused it, such as after its prompt was denied) the server doesn't start, and the card says "Vortex could not get its token from the keychain. Restart Vortex and click Always Allow when macOS asks."; turning Keys on again asks too.
- Connect runs the user's own `claude`, else the newest copy that the Claude app keeps for itself, as Agents do (`ClaudeCodeClient.copies`): the app's chats read the same settings. None found reads as not installed.
- For the user's own the shell (zsh, bash or fish) is asked only for its PATH, between two `__vortex_claude_path__` lines (5 s): what startup files print is never read. Vortex looks in each absolute directory of it, then in ~/.local/bin, ~/.claude/local (an old install .zshrc reaches by an alias), /opt/homebrew/bin and /usr/local/bin.
- It runs only an absolute path to an existing executable file, checked before the run.
- With that path run `claude mcp remove`, as a name that is there is refused, and `claude mcp add`, both by Platform's `ClaudeCodeClient`: 20 s each at most, non-interactive (`shell -c`), so nothing lands in shell history, and never while another command changes Claude Code's files, such as Agents' own.
- The whole step ends 30 s after it began on the clock, the shell's first start included: the failure line shows exit code 143. Only what `claude` is just at goes on to its end, as it writes its own files.
- In QA `claude` is where `sim set claude=command|app|none` says, and `sim shell match="'mcp' 'add'" exit=0` answers for it. Unscripted it knows no server (`'mcp' 'get'` ends with 1).
- The token goes in the environment (`VORTEX_MCP_TOKEN`), never into the command Vortex builds, the screen, the logs, QA's state or snapshots; output is never kept.
- That guards Vortex's own outputs only: while it runs, the user's other programs can see the token in the shell's environment and in `claude`'s arguments, and Claude Code then keeps it in ~/.claude.json.
- Success: "Connected ✓", saved as `addedToClaudeCode`, and until a session is live "Open chats join after Claude restarts."
- `claude` missing: "Claude Code isn't installed" with the link to claude.com/claude-code; any other failure, the time limit included: one fixed line with the exit code. Both add "Copy command" (concealed) and "Run it in Terminal".
- Removed, Keys leave Claude Code, whatever they last knew of it, also while they are just being connected: `claude mcp remove`, judged by `claude mcp get`. If the server stays there, the feature's page in the catalog shows the command that takes it out. Undo, or adding them again, connects them anew.
- The step is done (`onboardingStepsDone` has `secrets`) after a success, once a client has connected (`hasConnected`), or while a session is live; checked at start too. After a new port it isn't any more.
- In a QA run, 47823 (the user's own Vortex) counts as taken: Settings refuses it, and a port of 47823 found in secrets.json is never served on; the status says "Not running: Port 47823 is taken".
- While Vortex is blocked (a required permission is off), the MCP server goes on, and a request can be answered only on its card, as the window doesn't open.
