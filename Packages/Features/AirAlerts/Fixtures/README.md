# Fixtures

Answers of siren.pp.ua, which the tests read from this folder. Nothing here comes from the network at test time.

| File | Source | Captured |
| --- | --- | --- |
| `siren-alerts-1.json` | `GET https://siren.pp.ua/api/v3/alerts`, as served, with `curl` | 2026-12-02 10:15:48 UTC: 39 entries, 43 alerts; `X-Snapshot-Age: 0.564` |
| `siren-alerts-2.json` | The same, 46 minutes later: Poltava raion's alert ran on, its `lastUpdate` moved but not its level's `createdAt`, and the oblast's other three raions had theirs | 2026-12-02 11:02:02 UTC: 38 entries, 42 alerts; `X-Snapshot-Age: 0.607` |
| `siren-20261202T231427Z.json` | `GET https://siren.pp.ua/api/v3/alerts`, as served, with `curl` | 2026-12-02 23:14:27 UTC: 25 entries, 30 alerts; `X-Snapshot-Age: 1.855` |

The region tree the feature bundles, `Sources/Resources/regions.json`, is `GET https://siren.pp.ua/api/v3/regions`, captured as served at 2026-12-02 10:15:06 UTC (203,940 bytes). On 2026-12-24 siren.pp.ua served the same places with one moved: Mykolaiv's hromada, 926, out of raion 98 and at the top, a `State` as Kharkiv; the tests make that list from the bundled one.

The headers of `GET https://siren.pp.ua/api/v3/alerts`, captured with `curl` on 2026-12-02 (review 2, R4; no body kept):
- 16:42:15 UTC, a 200: `X-Snapshot-Age: 1.83`, `X-Cache-Status: HIT`, `Cache-Control: public, max-age=1`, and its ETag.
- 16:42:18 UTC, a 304 to `If-None-Match` with that ETag: `X-Snapshot-Age: 1.83`, `X-Cache-Status: HIT`. A 304 tells the age too, so an answer without it is never good.
- The age comes from nginx's cache: 3 s later it still read 1.83, so it can read a few seconds low.
- An answer nginx serves from its cache while siren.pp.ua fails says `X-Cache-Status: STALE`, with the age it had then: it is never good (review 2, N5). None was seen.
