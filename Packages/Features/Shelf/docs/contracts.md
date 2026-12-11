# Contracts

## Provides
- `ShelfModule` — id `shelf`, tab, `acceptsFileDrops`, `receiveFiles(_:)`, `setEnabled(_:)` starts and stops expiry.
- The catalog's description: one line, details, author; Recommended; it keeps copies of its files in the folder Shelf/ and the table `shelf_item`, which Erase Data deletes (no own erase hook).
- `@Shared(.notchIndicators)["shelf"]`: tray and the number of files that came by themselves and still have their dot (no ears while there are none, whatever else is on the shelf), flashing in a color when such files arrive.
- Home widget `shelf.files` ("Files") on the grid: Large 2×2 first, which Add to Home takes and Home's first layout gives it outside Ukraine (Ukraine's gives Medium), then Medium 2×1 and Wide 4×1; its `sample`, files, a note and a link, for Home's editor.

## Uses
- VortexCore: `FeatureModule`, `@Dependency(\.database)`, `databaseIsOnDisk` with its own migrator (`shelf.v1`), `DataFolder`, design system, `Text(age:now:)`.
- VortexPlatform: `ColorWell` (flash colors), `dropTarget` (drops from other apps), `DragSourceArea` (dragging out), `FileClient` (info, copies, open, Show in Finder, folder picker, `changes` of the watched folder), `QuickLookClient`, `FileThumbnail`, `FileIcon`.
- The shell gives it files dropped on the menu bar icon (none on macOS 26, where the drop never reaches Vortex) and opened with Vortex; Tools/CLI/vortex opens files with Vortex.
