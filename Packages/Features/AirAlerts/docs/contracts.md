# Contracts

## Provides
- `AirAlertsModule`: id `airalerts`, title, symbol `megaphone`, `makeTab()`, `makeSettings()`, `makeHomeWidgets()`; `setEnabled(true)` reads the bundled tree and map.
- Home widget `airalerts.status` ("Your hromada") on the grid: Small first, then Medium.
- Home widget `airalerts.map` ("Map") on the grid: Medium first, then Wide and Full.
- Not in Features/Registry yet: it joins once it brings its catalog media.

## Uses
- VortexCore: `FeatureModule`, `HomeWidget` and `HomeWidgetPreview`, the design system, `DataFolder` for its settings.
- VortexPlatform: `FileClient.open` for the links to the sources.
