# Settings

Stored in `DataFolder/airalerts.json`; a key that can't be read falls back to its default.

| Setting | Default | Notes |
| --- | --- | --- |
| Area (`area`) | none | An official region id: an oblast, a raion or a hromada, Kyiv, Crimea and cities such as Kharkiv among the oblasts; the UI calls it the person's area, «регіон», whatever its kind. Chosen in the tab or here. One a new region list no longer has: the row asks to choose it again. A file from before 4 December 2026 keeps it under `hromada`, which isn't read: it is chosen again. |
| In the notch (`showsInNotch`) | off | The megaphone and the alert's time next to the notch; priority `.danger`. |
| Notifications (`notifies`) | off | When an alert over the area or a part of it starts, and when the last fresh one over the area or a part of it ends, or one of a day that its status shows, leaving it calm, and once when the data is gone because siren.pp.ua isn't answering, or the Mac is offline. Turning it on asks for Notifications if macOS hasn't allowed them; their row shows while it is on. |
| City names on the map (`showsCityNames`) | on | Kyiv, the other oblast centres, Simferopol and Sevastopol on the tab's map and the Map widget at 4×2. A file from before the setting reads on. |

While the notch or notifications are on and an area is chosen, the alerts are asked for with the window closed;
otherwise only while a view of the feature is on screen.

Settings also link to the sources: siren.pp.ua, and the map's dataset on HDX.
