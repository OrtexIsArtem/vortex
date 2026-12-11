# Settings

| Setting | Default | Notes |
| --- | --- | --- |
| Administrator permission | not given | the sudoers rule lid-closed mode needs (data.md), given through macOS's prompt the first time that mode turns on |

- No shortcut: its page in Settings › Features shows no shortcut row.
- The row says whether the permission is given, read again each time the page shows.
- While it is given, «Remove permission» removes the rule through the same macOS prompt; cancelled, nothing changes.
- Removed while lid-closed mode is on, SleepDisabled goes off with it, and the mode becomes Stay awake; removed while the Mac still won't sleep, as `sudo -n` couldn't turn it off, the mode becomes Standard.
- The mode is no setting: it is never saved, and every launch starts in Standard.
