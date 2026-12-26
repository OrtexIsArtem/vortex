# Data

Stay Awake keeps nothing of its own: no tables, no migrations, no `keepawake.json`, no folder. The mode is read from macOS, with Vortex's assertion in memory.

| What | Where | How long |
| --- | --- | --- |
| The sudoers rule: this user may run exactly `/usr/bin/pmset -a disablesleep 1` and `… 0` as root without a password | /etc/sudoers.d/vortex-stay-awake-<uid>, one per macOS user, root:wheel, mode 0440, checked by `visudo -cf` before it moves in place | Until «Remove permission» on its settings page, or `sudo rm` in Terminal |
| SleepDisabled, macOS's own power setting, whoever set it | macOS's power settings, kept across restarts; read from IOPMrootDomain | Until a click on the filled cup or a countdown's end turns it off, whoever set it; the automatic undo (quit, launch, start, stop) turns off only Vortex's own, as its record says |
| Vortex's record that it turned SleepDisabled on | DataFolder/sleep-disabled, an empty file (Platform's `OwnSleepDisabled`) | From a successful `sudo -n … 1` until Vortex turns it off, or macOS's changes show it go from on to off (a lone read never clears it); none for one already on from outside |

- The rule names one user and two commands, nothing else; sudo skips the file while its name has a dot, as the temporary one beside it has.
- Removing the utility leaves the rule, and so does deleting Vortex: it then only lets this user turn sleep off and back on. Adding the utility again reaches «Remove permission»; README.md has the command for whoever has deleted Vortex.
- Its catalog page shows no "keeps" line and no Erase Data. Once the utility stops with the rule in place, the page says that the rule stays, with the command that deletes it (`leftovers`), until the utility starts again or Vortex quits.
