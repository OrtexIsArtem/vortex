# Settings

| Setting | Default | Notes |
| --- | --- | --- |
| Claude Code (`isConnected`, `isTakenAway`) | not connected | Connect, or "Connected ✓" with how many open chats are heard and the example. The first says whether the plugin was there when Vortex last looked, the second that Vortex took it out itself, as the feature was removed: then it comes back with the feature |
| Finished tasks (`finishedTasks`) | over a minute | Whose "Done" passes at the notch: `overAMinute` (60 s and longer), `all` or `none` |
| Shortcut for Claude's chats | none | Recorded on the feature's page; stored by KeyboardShortcuts as `claudeChats`. Erase Data forgets it |

- Kept in DataFolder/agents.json; a key that can't be read falls back to its default.
- The step in the onboarding and on the catalog's page is the settings' first row, and shows there until Claude Code is connected; on the page it then stays, to say so, until one leaves.
