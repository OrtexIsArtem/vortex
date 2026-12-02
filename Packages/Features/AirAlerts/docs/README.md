# Air Alerts

Air-raid alerts across Ukraine, from the official Ukraine Alarm data: a map by raion and the status of the person's
hromada. Stale or missing data never reads as "no alert".

| File | What it covers |
| --- | --- |
| behavior.md | levels, freshness, sources, the map, the tab, names and search, the widgets |
| settings.md | settings and their defaults |
| data.md | what is stored, and the region tree and map the feature bundles |
| contracts.md | what the feature gives to others and takes from Core and Platform |

The rules are plain values, each with its tests: `Snapshot` (both sources' decoders), `Status` (levels), `Freshness`,
`SourceSwitch`, `RegionTree`, `Transliteration`, `UkraineMap`. `MapTools/` makes the map; `Fixtures/` holds the
sources' answers the tests read.
