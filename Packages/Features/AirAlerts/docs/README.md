# Air Alerts

Air-raid alerts across Ukraine, from the official Ukraine Alarm data through siren.pp.ua: a map by raion and the person's oblast,
raion or hromada. Stale or missing data never reads as "no alert". It goes online only while added and something shows its alerts.

| File | What it covers |
| --- | --- |
| behavior.md | levels, freshness, sources, the map, the tab, the widgets, the notch and notifications, QA recipes |
| settings.md | settings and their defaults, the token among them |
| data.md | what is stored, and the region tree and map the feature bundles |
| contracts.md | what the feature gives to others and takes from Core and Platform |

The rules are plain values with their tests: `Snapshot`, `Status`, `Freshness`, `SourceSwitch`, `RegionTree`,
`UkraineMap`, `MapZoom`; `Polling` holds the timing. `AirAlertsFeature` runs them; `MapTools/` makes the map;
`Fixtures/` holds the sources' answers the tests read.
