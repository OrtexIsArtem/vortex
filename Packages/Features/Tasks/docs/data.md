# Data

Tables are created by the feature's migrator (`tasks.v1`, `tasks.v2`, `tasks.v3`) before its first query.

| What | Where | How long |
| --- | --- | --- |
| A task: number, title, priority, when taken and done, source (app, window title, page address), the part's size and place on the screen, the screen's size, recognized text | table `tasks_task`, one row per task | until deleted, or 30 days after it was done |
| The last number given | table `tasks_counter` | always |
| The framed part, PNG | DataFolder/Tasks/<id>/crop.png | with its task |
| The whole screen, HEIC | DataFolder/Tasks/<id>/screen.heic | with its task |

- DataFolder/tasks.json (whether the old Screen Recording prompt was shown) is no longer read or written; an old file stays as it is.
- Numbers are never given twice: the next is one more than the highest ever given, also after that task is deleted.
- If another Vortex took the number a capture showed, it saves with the next one, and an untouched "Task N" title follows.
- An untouched or emptied title is kept empty and reads as "Task N" in the app's language of the day. `tasks.v3` empties the default titles saved before this rule, in English or in Vortex 0.1.0's Ukrainian; a number of 1000 or more was saved with a group separator, so its title stays as it is.
- The pictures are written before the row, so a row always has them; at launch, picture folders without a row are deleted, unless the database is only in memory because its file didn't open.
- A deleted task's row goes at once, its pictures once the deletion can't be taken back (5 s, or the next change that can be); taken back, the row is written again as it was. If Vortex quits meanwhile, the deletion stands.
- Rows this version can't read (written by a newer Vortex) are skipped and kept.
- Recognized text is kept as it was read; without case and accents, for search, it is only in memory. It is NULL until both pictures were read; empty text means none was found. A read that fails, as with a nearly full disk, writes nothing, and the next launch reads both pictures again.
- The part's place and the screen's size are in points; tasks saved before `tasks.v2` have none, and the whole screen shows them undimmed.
- The whole screen is saved as taken; the dimming around the part is only drawn when it is shown.
- A change in the card writes only its own column (title, priority, done), never the whole row.
