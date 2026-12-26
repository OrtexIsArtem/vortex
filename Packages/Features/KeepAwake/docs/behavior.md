# Behavior

## The cup
- Its one button in Home's utilities strip, a cup, cycles three modes: Standard → Stay awake → Stay awake, lid closed → Standard.
- The cup is brighter with each: gray in Standard, ringed with the cup in the text's color in Stay awake, filled with the cup cut out with the lid closed.
- The cup mirrors macOS: SleepDisabled on, whoever turned it on (Vortex, Terminal, another app), is lid-closed mode; otherwise Stay awake while Vortex holds its assertion, and Standard if not. Other apps' assertions don't show.
- macOS's SleepDisabled is read as the utility starts, before each click, and at each post of macOS's power settings notification (with two reads after it), never polled.
- Changed outside Vortex, the cup follows at once, without a caption; while a switch is under way it waits, and the switch's landing settles it.
- A click that finds macOS other than the cup shows only brings the cup to the truth, with that mode's caption.
- A click leaves the strip out and the window as it is.
- While SleepDisabled goes on or off, while «Remove permission»'s prompt shows, or while the countdown runs, clicks do nothing.
- No shortcut, as the mode would change unseen; no notch indicator.

## The caption
- After each click a caption left of the strip, at the cup's height, names the mode and says what it does, for 3 s; a new click starts the 3 s again.
- With the pointer over the cup it shows the same words; the cup has no tooltip.
- Standard: "Your Mac sleeps as usual."
- Stay awake: "Won't sleep while the lid is open."
- Stay awake, lid closed: "Won't sleep, even with the lid closed, until you turn it off."

## The modes
- Standard: macOS decides, as without Vortex.
- Stay awake: a power assertion (PreventUserIdleSystemSleep) keeps the Mac from sleeping when idle; the display still sleeps, and closing the lid still sleeps the Mac. No password.
- Stay awake, lid closed: SleepDisabled (`pmset -a disablesleep 1`), with Vortex's assertion when Vortex turned it on: neither the lid nor idleness sleeps the Mac.
- A click on the filled cup turns SleepDisabled off for real, whoever turned it on, and Vortex's assertion goes: Standard.
- In lid-closed mode, closing the lid darkens the built-in display (`pmset displaysleepnow`), unless another display is on; a lid closed already as the mode comes on stays as it is.
- SleepDisabled turned off outside Vortex leaves Stay awake while Vortex holds its assertion, else Standard.

## The password, once
- The first time lid-closed mode turns on, the caption first says "To keep your Mac awake with the lid closed, macOS asks for an administrator password once."; macOS's prompt comes 1.5 s later, and the line stays while it shows. A stop meanwhile keeps the prompt away.
- macOS's own administrator prompt then installs the rule (data.md); SleepDisabled then goes on and off with `sudo -n`, and nothing asks again, either way.
- A cancelled prompt keeps Stay awake, and the caption says the password wasn't entered; one that fails, or `sudo -n` that fails, says it couldn't be turned on.
- A click on the filled cup without the rule says "To let your Mac sleep again, macOS asks for an administrator password once."; macOS's prompt comes 1.5 s later, installs the rule and turns SleepDisabled off: Standard.
- Cancelled or failed, the cup stays filled, the caption says the password wasn't entered or it couldn't be turned off, and the next click asks the same way. Either prompt's landing reads macOS again: changed meanwhile to what the prompt asked for, the cup shows that mode, with its caption.
- When `sudo -n` can't turn SleepDisabled off, the cup stays filled and the caption says it still won't sleep; the next click asks for the password, the same way.
- While the prompt shows, a click there puts neither the strip nor the window away.
- Removed with the rule in place, its catalog page says that the administrator permission stays on this Mac, and shows the command that deletes it, with Copy.

## Low battery
- On battery at 15% or less, in Stay awake or with the lid closed, the countdown covers the window; the shell opens the window for it.
- With the lid closed it runs only with the rule, as its end turns SleepDisabled off; without it, none comes, and one under way as lid-closed mode comes on ends.
- It never takes the place of another feature's cover, as keyboard cleaning's lock screen: it waits, and the next battery or heat notification tries again.
- It says "Battery below 15%" and "Your Mac sleeps in 10 s", counting down each second, with «Cancel».
- No Cancel within 10 s: Standard, SleepDisabled off whoever turned it on, the assertion gone, then the Mac sleeps (`pmset sleepnow`); SleepDisabled still on, it doesn't sleep, and the cup says so.
- Cancel: the mode stays, the window closes, and the countdown comes again at 10% ("Battery below 10%") and at 5%, then no more.
- Plugged in, the alarms start over at 15%, and a battery's countdown under way ends. The battery comes from IOKit's power-source notifications, never polled.

## Heat
- In lid-closed mode, with the rule, as the thermal state turns critical, the same countdown comes, titled "Your Mac is running hot"; it ends with lid-closed mode.
- A hot spell counts as seen only once its countdown starts: one that comes during a battery's countdown, or under another cover, counts down at the next notification; after Cancel only a new spell does.

## What Vortex turns off by itself
- The automatic undo, at launch (before any feature starts, in safe mode too), as the utility starts and stops, and at quit, turns off only the SleepDisabled Vortex turned on, as its record says (data.md); one set outside Vortex stays, and the cup shows it filled.
- At quit, while Vortex has SleepDisabled on, it goes off in the quit's own turn (Platform's `OwnSleepDisabled`); an undo that fails leaves the record for the next launch. The assertion ends with the process.
- When the utility stops, the assertion goes if held, and a countdown ends without sleep.
- A switch that lands after the utility stopped is undone as Vortex's own.
- The mode is never saved: it is read from macOS each time.
