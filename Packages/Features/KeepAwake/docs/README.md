# Stay Awake

One button in Home's utilities strip, a cup, cycles how the Mac sleeps: Standard, Stay awake while the lid is open, and Stay awake with the lid closed, the cup brighter with each and a caption beside it naming the mode. A utility: no tab.

| File | What it covers |
| --- | --- |
| behavior.md | the cup, the caption, the three modes, the password once, low battery, heat, what Vortex turns off by itself |
| settings.md | the administrator permission and «Remove permission»; no shortcut |
| data.md | nothing kept; the sudoers rule it installs, and SleepDisabled |
| contracts.md | the utility action, the button's state, the cover, the clients it uses |

Code: KeepAwakeFeature.swift (the modes, the rule, the countdown; tested), KeepAwakeModule.swift (registry entry, utility action, cover, settings), Views/ (the countdown, the settings row), KeepAwakeQA.swift (QA mode's `keepawake` command and state).
