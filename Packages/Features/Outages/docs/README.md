# Power Outages

Today's and tomorrow's outage schedule of the person's queue in Ukraine, half-hour by half-hour, with the time to the
next change; a round every 15 minutes reads it from the region's sources, and the notch and a notification can warn.

| File | What it covers |
| --- | --- |
| behavior.md | rounds, the tab, the widgets, the warnings, and when an answer is shown |
| settings.md | the region, operator and queue, and the two warnings |
| data.md | what is stored |
| contracts.md | what the feature gives and takes, its 18 regions' sources, and how each source's format reads |

Code: Schedule/ (the model, Kyiv time), Registry/ (regions, sources), Parsers/ (one per format), Fetching/ (rounds,
saved answers), Views/, OutagesQA. Tests read real answers in Fixtures/; its README says where and when each came from.
