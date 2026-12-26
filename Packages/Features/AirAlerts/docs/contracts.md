# Contracts

## Provides
- `AirAlertsModule`, in Features/Registry after Keys: id `airalerts`, symbol `megaphone`, Beta, never recommended; `makeTab()`, `makeSettings()`, `makeHomeWidgets()`; `setEnabled` starts and stops the feature, which asks siren.pp.ua only while its views, the notch or notifications show the alerts.
- `internetAccess`: `siren.pp.ua` alone. `keeps`: the area, the switches and the latest list of regions; no `eraseNote` and no `eraseData()`, as nothing lives outside its settings file and folder.
- `country`: Ukraine, `UA`, with the time zones Europe/Kyiv, Europe/Simferopol (Crimea) and the old Europe/Kiev, Europe/Uzhgorod and Europe/Zaporozhye, labelled "For Ukraine": on a Mac whose region or time zone is Ukraine's, the onboarding's Features page lists it first, checked on a first run, with Internet; elsewhere only its catalog page adds it.
- `permissionNeeds`: Notifications, optional, so never a yellow dot in the sidebar.
- Home widget `airalerts.status` ("Your area") on the grid: Small first, then Medium; its `sample`, Kyiv under a red alert, for Home's editor.
- Home widget `airalerts.map` ("Map") on the grid: Medium first, then Wide and Full; its `sample` reads the feature's store for the map alone, which `start` reads from the bundle.
- Both widgets set `opensTab`: a click on either on Home, which has no control of its own, opens the tab.
- Its entry in `@Shared(.notchIndicators)`: priority `.danger`, the megaphone tinted with the level; an alarm at the place's level at a start that `News` says alarms, live or late data alike, never for an alert of a day; the alarm ends as soon as no alert under a day old is left over the place or inside it; a green flash at the all clear, from live data only.

## Uses
- VortexCore: `FeatureModule`, `Country`, `InternetAccess`, `HomeWidget` and `HomeWidgetPreview`, `NotchIndicator` with `tint`, `PermissionNeed`, `PermissionPage`, the design system and its `isWindowOpen`, `DataFolder`.
- VortexPlatform: `InternetClient.get` only, with its own id; `NotificationClient.post`; `PermissionsClient.refresh`; `SystemClient.powerEvents` and `relaunch`; `FileClient` for the region list and the links; QA's `register` calls in debug builds.
- The continuous clock, for sleeping and for the age of the data (`elapsedTime`, which counts sleep).
