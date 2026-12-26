# Contracts

## Provides
- `OutagesModule`: id `outages`, title "Power Outages", symbol `bolt`, Beta; in Features/Registry after Keys.
- `internetAccess`: the 8 hosts below, each with when it's reached, and "Checks your region's schedule every 15 minutes".
- `country`: Ukraine, `UA`, with the time zones Europe/Kyiv, Europe/Simferopol (Crimea) and the old Europe/Kiev, Europe/Uzhgorod and
  Europe/Zaporozhye, labelled "For Ukraine": on a Mac whose region or time zone is Ukraine's, the onboarding's Features
  page lists it first, checked on a first run, with Internet; elsewhere only its catalog page adds it.
- Home widgets on the grid: `outages.now` ("Now"), Small first, then Medium and Wide; `outages.spiral` ("Spiral"), Medium. Their `sample`s are the same views on a store of their own: `State.sample` and a reducer that does nothing.
- Both widgets set `opensTab`: a click on either on Home, which has no control of its own, opens the tab.
- The notch indicator, priority `.situation`, while its switch is on; the notification `outages.off`.
- An optional need: notifications, asked for only as their switch turns on.

## Uses
- VortexCore: `FeatureModule`, `Country`, `InternetAccess`, `HomeWidget`, `NotchIndicator`, `PermissionNeed`, the design
  system, `isWindowOpen`.
- VortexPlatform: `InternetClient.get` for every request, under the feature's id; `FileClient` for the saved answers
  and for the pages opened in the browser; `NotificationClient.post`; `PermissionPage.open`; `SystemClient.powerEvents`
  and `relaunch`; `PermissionsClient.refresh`; `reduceMotion`. QA: `QA`, `QAPermissions`, `sim internet`, `sim sleep`,
  `sim wake`.

## Sources (Registry/)
- Each region's operators, each with its schedule page, its "find your queue" page, its numbering and its sources in order.
- Kyiv and DTEK Dnipro: YASNO, then outage-data-ua. CEK: YASNO, then Svitlobot (outage-data-ua has no CEK queues).
- Kyiv Oblast and Odesa: outage-data-ua, then Svitlobot.
- Poltava: POE, then Svitlobot. OE_OUTAGE_DATA writes POE's "off, then switching" hour as msecond, so it's left out.
- Ivano-Frankivsk, Zhytomyr, Rivne: the operator's own page or API, then OE_OUTAGE_DATA, then Svitlobot.
- Chernivtsi and Mykolaiv: the operator's own page or API only.
- Lviv, Cherkasy, Chernihiv, Kharkiv, Khmelnytskyi, Ternopil, Zakarpattia, Zaporizhzhia: OE_OUTAGE_DATA, then Svitlobot.
- Every request goes to one of 8 hosts over https: app.yasno.ua, raw.githubusercontent.com, www.poe.pl.ua,
  be-svitlo.oe.if.ua, www.ztoe.com.ua, www.roe.vsei.ua, oblenergo.cv.ua, off.energy.mk.ua (`RegistryTests`).
- Only Prykarpattiaoblenergo, Zhytomyroblenergo and Svitlobot are told the queue; the rest send every queue.
- Poltava, Chernivtsi and Mykolaiv take two answers each: the regimes, tomorrow's page, the queues' ids.

## Formats (Parsers/, ParserTests on the answers in Fixtures/)
- YASNO: Definite off, NotPlanned on, a half-hour neither covers unknown.
- DTEK's format: first/second off and mfirst/msecond maybe for that half; maybe both.
- In OE_OUTAGE_DATA's files an m-word is maybe all hour, never on: it writes "off, then switching" as msecond.
- POE's switching half-hour is maybe.
- POE's empty page means no schedule today.
- Chernivtsi's "можливо заживлені" is maybe.
- Mykolaiv: OFF and SURE_OFF off, PROBABLY_OFF maybe.
- Mykolaiv: a day without the queue's rows is unknown.
- Mykolaiv: a row of another queue's id rejects the answer.
- Svitlobot per hour: 0 on, 1 off, 2 off then on, 3 on then off.
