# Settings

| Setting | Default | Notes |
| --- | --- | --- |
| Claude Code (`isConnected`, `isTakenAway`) | not connected | Connect, or "Connected ✓" with how many open chats are heard and the example. The first says whether the plugin was there when Vortex last looked, the second that Vortex took it out itself, as the feature was removed: then it comes back with the feature |
| Finished tasks (`finishedTasks`) | over a minute | Whose "Done" passes at the notch: `overAMinute` (60 s and longer), `all` or `none` |
| 5-hour limit in the notch (`fiveHour`: `isOn`, `threshold`) | on, from 70% | A word once so much of it is used, then a marker (behavior.md): from 50% to 95% by 5. Off, neither shows, and the numbers stay on the cards. A new threshold counts at once, also for a limit the notch has told of |
| Weekly limit in the notch (`week`) | on, from 90% | The same |
| Shortcut for Claude's chats | none | Recorded on the feature's page; stored by KeyboardShortcuts as `claudeChats`. Erase Data forgets it |

- Kept in DataFolder/agents.json; a key that can't be read falls back to its default.
- The step on the catalog's page is the settings' first row, and shows there until Claude Code is connected; then it stays, to say so, until one leaves. In the onboarding one click connects Claude Code to Agents and to Keys (Shell's onboarding.md).
