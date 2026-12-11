# Contracts

## Provides
- `HomeModule`: id `home`, the Home tab; built in (`isBuiltIn`): always added and running, never in the catalog, never stopped after a crash.
- `setEnabled(true)` starts following `@Shared(.runningHomeWidgets)` and `@Shared(.homeAddRequests)`, and `setEnabled(false)` stops it.
- `@Shared(.featuresOnHome)`: the features with a widget on Home as saved, the editor's edits counted once Done keeps them; only Home writes it.
- Takes each feature out of `homeAddRequests` once it has put its first widget on Home or found no room; a request that comes while the editor is open waits for it to end.
- `@Shared(.noRoomOnHome)`: Home puts in each feature whose request found no room, and takes it out once a widget of the feature is on Home, however it got there, or once its first widget would fit, the way Add to Home puts it, as when another widget goes; the shell empties it as the tab changes.
- QA mode (debug builds, HomeQA.swift), while the open window shows Home: the command `home edit|done|cancel|feature id=|back|search [text=]|hover [id=]|select [id=]|resize id= size=|add id= [size=]|remove id=|move id= column= row=|button x= y=|button slot`, each what the editor's control sends (`search` what the panel's search field holds; `select [id=]` a click on a widget on Home, or on the grid where none is; `button x= y=` a drag that drops the utilities button's center there, in points from the top left of Home's column as a snapshot shows it, `button slot` one onto its slot), and the state section `home`: the layout, the editor's draft, the button's place in both and where it shows (`buttonShows`), what shows, the editor and the widget selected in it, the copy, the requests and those that found no room.

## Uses
- VortexCore:
  - `HomeWidget`, `HomeWidgetSize`, `HomeGrid`, `HomeWidgetPlace`, `HomeWidgetInfo`, `View.homeWidgetCard(size:)`; a widget's `sample` in the editor's panel and its copies, its `view` without one, and its `view` on Home always; its `opensTab`, for a click outside the editor;
  - `HomeFirstLayout` and the shared key `homeFirstLayout`: the first layout the shell tells for this Mac, which Home reads once, as it first has a widget to lay out;
  - the environment values `homeWidgets` (the views of the running features' widgets), `windowRequest` (the editor's large window with the focus), `showCatalog` ("More widgets in Features"), `showFeature` (a click on a widget that opens its feature's tab), `utilitiesDock` (the dock's buttons with the states they switch, whether its strip is out, and what the button, a click outside and a button do), `isWindowOpen` (closing ends the editor as Cancel does) and `notchCutout` (Home's width and the utilities button's place follow it, and the notch row widget reads it);
  - the design system (`VortexColor.dock`, `.panel`, `.destructive` on «Прибрати», `WarningMark` on the utilities button and the strip, the capsule button styles).
- VortexPlatform: `QA`, in debug builds.
