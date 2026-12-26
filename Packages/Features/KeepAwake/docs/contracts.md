# Contracts

## Provides
- `KeepAwakeModule`: id `keepawake`, a utility (`UtilityModule`, no tab), not recommended; settings; a cover; `setEnabled` starts it, reading macOS's SleepDisabled, and stops it with the automatic undo.
- The catalog's description: one line, details that say lid-closed mode needs an administrator password once, author; keeps nothing; media in Resources/Catalog: a still and a clip of the strip in each mode, from QA snapshots, until the rig records it.
- One utility action, `keepawake.mode` ("Stay Awake", help "Switch how your Mac sleeps", `cup.and.saucer`): window `.unchanged`, no permission, no shortcut; it sends `buttonTapped`.
- Its button's state in `@Shared(.utilityButtons)` under `keepawake.mode` while it runs: the look (plain, ring, filled) and the caption, with whether it shows; nil once it stops.
- Its entry in `@Shared(.leftovers)` once it has stopped with the rule in place: what stays, and the command that deletes it; nil once the rule goes or it starts again.
- Its cover, `makeWindowCover()`: the countdown. It puts `WindowCover(feature: "keepawake")` in `@Shared(.windowCover)` as the countdown starts and takes it down as it ends, however it ends.
- QA mode (debug builds, KeepAwakeQA.swift): `keepawake press=cancel|remove` and the state section `keepawake` (mode, SleepDisabled as read, the assertion, caption and whether it shows, a switch under way, the rule, the next battery alarm, the countdown); the cup is the shell's `utilities press id=keepawake.mode`; the battery, lid, heat, rule, prompt and an outside SleepDisabled are `sim set`.

## Uses
- VortexCore: `UtilityModule`, `UtilityAction`, `UtilityButtonState` and `@Shared(.utilityButtons)`, `WindowCover` and `@Shared(.windowCover)`, `Leftover` and `@Shared(.leftovers)`, the design system (`SettingsRow`, `PrimaryCapsuleButtonStyle`, `.quietCapsule`).
- VortexPlatform:
  - `PowerClient`: `preventIdleSleep`, `battery`, `lidClosed`, `isOverheating`;
  - `SystemClient`: `isSleepDisabled` and `sleepDisabledChanges` (macOS's SleepDisabled, whoever set it), `hasSleepRule`, `setSleepRule` (macOS's administrator prompt: `.install`, `.installAndTurnOff` for a filled cup without the rule, `.remove`), `setSleepDisabled` (`sudo -n`: on, or off whoever set it), `undoSleepDisabledLeftOn` (the automatic undo, as it starts and stops: only Vortex's own), `sleepNow`, `darkenBuiltInDisplay`, `sleepRuleRemoval` (the command that deletes the rule by hand);
  - `QA` in debug builds.
- The shell: the strip kept out after a click on the cup and while macOS's prompt shows; the window opened for the cover and closed as it goes; at launch, before any feature starts, `undoSleepDisabledLeftOn`.
