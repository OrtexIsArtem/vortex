# Data

No tables.

| What | Where | How long |
| --- | --- | --- |
| The region, operator and queue, the two warnings, whether possible outages show, and the start of the last outage warned of, so that a relaunch doesn't warn again | DataFolder/outages.json | Until changed, or Erase Data |
| Each source's last good answers, with their validators and when they came, and its Retry-After's time | DataFolder/Outages/<source>.json | Until the source's next good answer or one without the queue, a region or operator that doesn't ask it, or Erase Data; the Retry-After's time till it passes |

The saved answers are the sources' own, read again after a relaunch: one file per source, the last queue asked for.
An answer without the queue replaces them too, so that a relaunch never shows the queue's older schedule from them.
A new region or operator deletes the saved answers of every source it doesn't ask: no round would read or replace them.
A Retry-After's time yet to pass stays in the file alone, so that a region chosen again doesn't ask the source before then.
The round the change cancels may still save on its way out; once over, it deletes those answers too.

The registry links pages, not files, except Kharkiv's "find your queue": its 2026–27 address list, a PDF linked only
from daily news posts. Check it each season.
