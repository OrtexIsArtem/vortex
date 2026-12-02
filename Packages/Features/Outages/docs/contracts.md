# Contracts

## Provides
- `OutagesModule`: id `outages`, title "Power Outages", symbol `bolt`, `makeTab()`, `makeSettings()`, `makeHomeWidgets()`.
- Home widget `outages.now` ("Now") on the grid: Small first, then Medium and Wide.
- Not in Features/Registry yet.

## Uses
- VortexCore: `FeatureModule`, `HomeWidget`, the design system (`SegmentedPicker`, `SettingsRow`, `.quietCapsule`).
- VortexPlatform: `FileClient.open` for the operator's page in the browser.

## Sources (Registry/)
- Each region's operators, each with its schedule page, its "find your queue" page, its numbering and its sources in order.
- Kyiv and DTEK Dnipro: YASNO, then outage-data-ua. CEK: YASNO, then Svitlobot (outage-data-ua has no CEK queues).
- Kyiv Oblast and Odesa: outage-data-ua, then Svitlobot.
- Poltava: POE, then Svitlobot. OE_OUTAGE_DATA reads POE's switching half-hour after an outage as on, so it's left out.
- Ivano-Frankivsk, Zhytomyr, Rivne: the operator's own page or API, then OE_OUTAGE_DATA, then Svitlobot.
- Chernivtsi and Mykolaiv: the operator's own page or API only.
- Lviv, Cherkasy, Chernihiv, Kharkiv, Khmelnytskyi, Ternopil, Zakarpattia, Zaporizhzhia: OE_OUTAGE_DATA, then Svitlobot.
- Every request goes to one of 8 hosts over https: app.yasno.ua, raw.githubusercontent.com, www.poe.pl.ua,
  be-svitlo.oe.if.ua, www.ztoe.com.ua, www.roe.vsei.ua, oblenergo.cv.ua, off.energy.mk.ua (`RegistryTests`).
- Only Prykarpattiaoblenergo, Zhytomyroblenergo and Svitlobot are told the queue; the rest send every queue.
- Poltava, Chernivtsi and Mykolaiv take two answers each: the regimes, tomorrow's page, the queues' ids.
