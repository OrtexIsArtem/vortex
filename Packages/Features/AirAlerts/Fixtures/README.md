# Fixtures

Answers of the alert sources, which the tests read from this folder. Nothing here comes from the network at test time.

| File | Source | Captured |
| --- | --- | --- |
| `siren-alerts-1.json` | `GET https://siren.pp.ua/api/v3/alerts`, as served, with `curl` | 2026-12-02 10:15:48 UTC: 39 entries, 43 alerts; `X-Snapshot-Age: 0.564` |
| `alerts-in-ua-active.json` | Not a capture: built from the example answer of `GET https://api.alerts.in.ua/v1/alerts/active.json` in the public docs, https://devs.alerts.in.ua/ | 2026-12-02 |

`alerts-in-ua-active.json`:
- Its first entry is the docs' example, with the comma the example misses after `location_oblast_uid` put back.
- The others follow the docs' fields and were written by hand, from the alerts of `siren-alerts-1.json`, to cover what the decoder maps: Crimea's id 29 and Sevastopol's 30, the cities of Kharkiv and Zaporizhzhia, a raion, a hromada, artillery shelling, and an alert without `alert_level`.
- No token was used: the API needs one. Task 5 replaces this file with a live capture through Keys' `run`.

The region tree the feature bundles, `Sources/Resources/regions.json`, is `GET https://siren.pp.ua/api/v3/regions`, captured as served at 2026-12-02 10:15:06 UTC (203,940 bytes).
