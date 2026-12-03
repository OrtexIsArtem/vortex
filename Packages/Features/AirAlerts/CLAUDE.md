# Air Alerts

Docs are in docs/: read docs/README.md, then only the file your change touches (see "Feature docs" in the root CLAUDE.md).
The rules are plain values with a test file each (Snapshot, Status, Freshness, SourceSwitch, RegionTree, UkraineMap). AirAlertsFeature runs them: its tests drive it on a test clock through Tests/Harness.swift (PollingTests, SafetyTests, NewsTests, TokenTests, NotchTests, OutageTests, AirAlertsFeatureTests). Change each with its tests.
The map comes from MapTools/generate-map.py: never edit Sources/Resources/Map/ by hand.
