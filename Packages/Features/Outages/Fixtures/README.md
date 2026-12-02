# Fixtures

Real answers of each source, recorded with `curl` on 2026-12-02 between 12:19 and 12:24 Kyiv time, each kept whole.
`recorded` in TestSupport.swift is that moment. Where a source takes a queue, the first one was asked for.

POE, Prykarpattia, ZTOE, Mykolaiv and OE_OUTAGE_DATA have no second answer, of "no schedule" or emergency outages: none
of them showed one when the fixtures were recorded. Record one when a source does.

| File | Recorded from | What it shows |
| --- | --- | --- |
| yasno-dnipro-301.json | https://app.yasno.ua/api/blackout-service/public/shutdowns/regions/3/dsos/301/planned-outages | DTEK Dnipro's 18 queues: today's schedule, tomorrow `WaitingForSchedule` |
| yasno-kyiv-902-emergency.json | https://app.yasno.ua/api/blackout-service/public/shutdowns/regions/25/dsos/902/planned-outages | Kyiv's 60 queues, `EmergencyShutdowns` today and tomorrow |
| outage-data-ua-kyiv-region.json | https://raw.githubusercontent.com/uapowerguardkit/outage-data-ua/main/data/kyiv-region.json | Kyiv Oblast today, with the emergency notice in `attention` |
| oe-poltava.json | https://raw.githubusercontent.com/yaroslav2901/OE_OUTAGE_DATA/main/data/Poltavaoblenergo.json | Poltava today, published the evening before; it writes POE's "off, then switching" hour as `msecond`, so Poltava doesn't read this mirror |
| poe-dynamicgpv-info.html | https://www.poe.pl.ua/customs/dynamicgpv-info.php | Poltava's table of the 12 sub-queues today; tomorrow not out yet |
| poe-dynamic-unloading-info.json | https://www.poe.pl.ua/customs/dynamic-unloading-info.php | The regimes in force: ГОП only, no emergency |
| prykarpattia-1.1.json | https://be-svitlo.oe.if.ua/schedule-by-queue?queue=1.1 | Ivano-Frankivsk 1.1 today, one outage ending "00:00" |
| ztoe-1.1.json | https://www.ztoe.com.ua/gpv/api/api-schedule.php?cherga_id=1&pidcherga_id=1 | Zhytomyr 1.1 today, 48 half-hours |
| roe-disconnections.html | https://www.roe.vsei.ua/disconnections | Rivne today, and tomorrow "Очікується" in every cell |
| chernivtsi-shutdowns.html | https://oblenergo.cv.ua/shutdowns/ | Chernivtsi's 12 groups today |
| chernivtsi-shutdowns-next.html | https://oblenergo.cv.ua/shutdowns/?next | Tomorrow not out yet: today's page again |
| mykolaiv-schedule-active.json | https://off.energy.mk.ua/api/v2/schedule/active | Mykolaiv today: OFF and PROBABLY_OFF by half-hour and queue id |
| mykolaiv-outage-queue-by-type-3.json | https://off.energy.mk.ua/api/outage-queue/by-type/3 | The ids of Mykolaiv's queues 1.1–6.2 |
| mykolaiv-time-series.json | https://off.energy.mk.ua/api/schedule/time-series | The half-hours' ids: 1 is 00:00–00:30, 48 is 23:30–00:00. Recorded at 18:49 |
| svitlobot-poltava-1.1.json | https://raw.githubusercontent.com/Svitlobot-official/timetables/main/poltava/1.1.json | Poltava 1.1's week from Monday: two days past, today, then null from tomorrow on |
