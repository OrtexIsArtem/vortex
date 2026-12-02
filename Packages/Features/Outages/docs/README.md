# Power Outages

Today's and tomorrow's outage schedule of the person's queue in Ukraine, half-hour by half-hour, with the time to the
next change. Fetching the schedules (the network, polling, saving the last good one) isn't built yet.

| File | What it covers |
| --- | --- |
| behavior.md | the tab and the widget, and when a source's answer is shown |
| settings.md | the region, operator and queue |
| data.md | what is stored |
| contracts.md | what the feature gives and takes, and its 18 regions' sources |

Code: Schedule/ (the model, Kyiv time), Registry/ (regions, operators, sources), Parsers/ (one per source format),
Views/. Tests read real answers in Fixtures/; its README says where and when each was recorded.
