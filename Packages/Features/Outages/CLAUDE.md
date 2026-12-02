# Power Outages

Docs are in docs/: read docs/README.md, then only the file your change touches (see "Feature docs" in the root CLAUDE.md).
The reducer is OutagesFeature (OutagesFeatureTests, OutagesRoundTests, OutagesWarningTests). The schedule and Kyiv time
are in Schedule/ (ScheduleTests), the regions and their sources in Registry/ (RegistryTests), one parser per source
format in Parsers/ (ParserTests, on the real answers in Fixtures/), the rounds and the saved answers in Fetching/.
Change each with its tests.
