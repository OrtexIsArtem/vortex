# Contracts

## Provides
- `KeepAwakeModule`: id `keepawake`, a utility (`UtilityModule`, no tab), not recommended; settings; a cover; `setEnabled` starts and stops it in Standard.
- The catalog's description: one line, details that say lid-closed mode needs an administrator password once, author; keeps nothing; media in Resources/Catalog: a still and a clip of the strip in each mode, from QA snapshots, until the rig records it.
- One utility action, `keepawake.mode` ("Stay Awake", help "Switch how your Mac sleeps", `cup.and.saucer`): window `.unchanged`, no permission, no shortcut; it sends `buttonTapped`.
- Its button's state in `@Shared(.utilityButtons)` under `keepawake.mode` while it runs: the look (plain, ring, filled) and the caption, with whether it shows; nil once it stops.
- Its cover, `makeWindowCover()`: the countdown. It puts `WindowCover(feature: "keepawake")` in `@Shared(.windowCover)` as the countdown starts and takes it down as it ends, however it ends.
- QA mode (debug builds, KeepAwakeQA.swift): `keepawake press=cancel|remove` and the state section `keepawake` (mode, caption and whether it shows, a switch under way, the rule, the next battery alarm, the countdown); the cup is the shell's `utilities press id=keepawake.mode`, the battery, lid, heat, rule and prompt are `sim set`.

## Uses
- VortexCore: `UtilityModule`, `UtilityAction`, `UtilityButtonState` and `@Shared(.utilityButtons)`, `WindowCover` and `@Shared(.windowCover)`, the design system (`SettingsRow`, `PrimaryCapsuleButtonStyle`, `.quietCapsule`).
- VortexPlatform:
  - `PowerClient`: `preventIdleSleep`, `battery`, `lidClosed`, `isOverheating`;
  - `SystemClient`: `hasSleepRule`, `setSleepRule` (macOS's administrator prompt), `setSleepDisabled` (`sudo -n`), `undoSleepDisabledLeftOn` (as it starts: what Vortex turned on and a crash left on), `sleepNow`, `darkenBuiltInDisplay`;
  - `QA` in debug builds.
- The shell: the strip kept out after a click on the cup and while macOS's prompt shows; the window opened for the cover and closed as it goes; at launch, before any feature starts, `undoSleepDisabledLeftOn`.
