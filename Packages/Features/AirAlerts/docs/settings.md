# Settings

Stored in `DataFolder/airalerts.json`; a key that can't be read falls back to its default.

| Setting | Default | Notes |
| --- | --- | --- |
| Area (`hromada`) | none | An official region id: an oblast, a raion or a hromada, Kyiv, Kharkiv, Zaporizhzhia and Crimea among the oblasts. The key keeps its name, so a hromada saved before reads as it did. Chosen in the tab or here. One a new region list no longer has: the row asks to choose it again. |
| In the notch (`showsInNotch`) | off | The megaphone and the alert's time next to the notch; priority 25. |
| Notifications (`notifies`) | off | When an alert over the place or a part of it starts, and when the last fresh one over the place or a part of it ends, or one of a day that its status shows, leaving it calm, and once when the data is gone because siren.pp.ua isn't answering, or the Mac is offline. Turning it on asks for Notifications if macOS hasn't allowed them; their row shows while it is on. |
| City names on the map (`showsCityNames`) | on | Kyiv, the other oblast centres, Simferopol and Sevastopol on the tab's map and the Map widget at 4×2. A file from before the setting reads on. |
| alerts.in.ua token | none | In the keychain, not in the file. Shown while the fallback is offered: debug builds, and releases once `fallbackIsReleased`. Save, Remove, "Get a token" (alerts.in.ua/api-request), "Try again" after a refused read. The same row opens from the tab's "Add a token" while siren.pp.ua isn't answering. |
| Use alerts.in.ua | off | Debug builds only, never saved: alerts.in.ua serves whatever siren.pp.ua does, while a token is saved. |

While the notch or notifications are on and a place is chosen, the alerts are asked for with the window closed;
otherwise only while a view of the feature is on screen.

Settings also link to the sources: siren.pp.ua, and the map's dataset on HDX.
