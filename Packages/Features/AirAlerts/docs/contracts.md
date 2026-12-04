# Contracts

## Provides
- `AirAlertsModule`, in Features/Registry after Keys: id `airalerts`, symbol `megaphone`, Beta, "For Ukraine", never recommended; `makeTab()`, `makeSettings()`, `makeHomeWidgets()`; `setEnabled` starts and stops the feature, which asks the sources only while its views, the notch or notifications show the alerts; `eraseData()` deletes the token.
- `internetAccess`: `siren.pp.ua`, plus `api.alerts.in.ua` "only if you add your alerts.in.ua token: every 15 min to check it, every 20 s while siren.pp.ua is down" while the fallback is offered; `keeps` and `eraseNote` name the token only then.
- `permissionNeeds`: Notifications, optional.
- Home widget `airalerts.status` ("Your area") on the grid: Small first, then Medium.
- Home widget `airalerts.map` ("Map") on the grid: Medium first, then Wide and Full.
- Its entry in `@Shared(.notchIndicators)`: priority 25, the megaphone tinted with the level; an alarm at the place's level when a region over it, or one inside it while no fresh alert covered all of it, newly carries an air alert under a day old, or a red one while the place's level isn't red, live or late data alike, but none for one of a day, even back after its end; the alarm ends as soon as no fresh alert is left over the place or inside it; a green flash at the all clear, from live data only.

## Uses
- VortexCore: `FeatureModule`, `InternetAccess`, `HomeWidget` and `HomeWidgetPreview`, `NotchIndicator` with `tint`, `PermissionNeed`, `PermissionPage`, the design system and its `isWindowOpen`, `DataFolder`.
- VortexPlatform: `InternetClient.get` only, with its own id; `KeychainClient` for the token; `NotificationClient.post`; `PermissionsClient.refresh`; `SystemClient.powerEvents` and `relaunch`; `FileClient` for the region list and the links; `ScrollDragArea` for the tab map's scroll and drag; QA's `register` calls in debug builds.
- The continuous clock, for sleeping and for the age of the data (`elapsedTime`, which counts sleep).
