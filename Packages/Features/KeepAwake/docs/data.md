# Data

Stay Awake keeps nothing of its own: no tables, no migrations, no `keepawake.json`, no folder. The mode lives in memory.

| What | Where | How long |
| --- | --- | --- |
| The sudoers rule: this user may run exactly `/usr/bin/pmset -a disablesleep 1` and `… 0` as root without a password | /etc/sudoers.d/vortex-stay-awake-<uid>, one per macOS user, root:wheel, mode 0440, checked by `visudo -cf` before it moves in place | Until «Remove permission» on its settings page |
| SleepDisabled, macOS's own power setting | macOS's power settings, kept across restarts | While lid-closed mode is on; turned off as it ends, at stop and at quit; at launch only if Vortex's record says Vortex left it on; one set outside Vortex, on before lid-closed mode, never |
| Vortex's record that it turned SleepDisabled on | DataFolder/sleep-disabled, an empty file (Platform's `OwnSleepDisabled`) | From a successful `sudo -n … 1` until Vortex turns it off (sudo, the remove prompt, the quit or the next launch) |

- The rule names one user and two commands, nothing else; sudo skips the file while its name has a dot, as the temporary one beside it has.
- Removing the utility leaves the rule; adding it again reaches «Remove permission». Without Vortex the rule only lets this user turn sleep off and back on.
- Its catalog page shows no "keeps" line and no Erase Data.
