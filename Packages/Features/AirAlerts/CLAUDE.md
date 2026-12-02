# Air Alerts

Docs are in docs/: read docs/README.md, then only the file your change touches (see "Feature docs" in the root CLAUDE.md).
The rules are plain values with a test file each (Snapshot, Status, Freshness, SourceSwitch, RegionTree, UkraineMap); AirAlertsFeature holds the state the views draw and is covered by AirAlertsFeatureTests. Change each with its tests.
The map comes from MapTools/generate-map.py: never edit Sources/Resources/Map/ by hand.
