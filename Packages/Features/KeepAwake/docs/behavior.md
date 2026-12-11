# Behavior

## The cup
- Its one button in Home's utilities strip, a cup, cycles three modes: Standard → Stay awake → Stay awake, lid closed → Standard.
- The cup is brighter with each: gray in Standard, ringed with the cup in the text's color in Stay awake, filled with the cup cut out with the lid closed.
- A click leaves the strip out and the window as it is.
- While a switch to lid-closed mode is under way, while SleepDisabled goes off on the way out of it, or while the countdown runs, clicks do nothing.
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
- Stay awake, lid closed: SleepDisabled (`pmset -a disablesleep 1`) and the assertion: neither the lid nor idleness sleeps the Mac until the mode goes.
- In lid-closed mode, closing the lid darkens the built-in display (`pmset displaysleepnow`), unless another display is on.
- A lid closed already as the mode comes on, as with a display of its own, stays as it is.

## The password, once
- The first time lid-closed mode turns on, the caption first says "To keep your Mac awake with the lid closed, macOS asks for an administrator password once."; macOS's prompt comes 1.5 s later, and the line stays while it shows. A stop meanwhile keeps the prompt away.
- macOS's own administrator prompt then installs the rule (data.md); SleepDisabled then goes on and off with `sudo -n`, and nothing asks again.
- A cancelled prompt keeps Stay awake, and the caption says the password wasn't entered.
- A prompt that fails, or `sudo -n` that fails, keeps Stay awake, and the caption says it couldn't be turned on.
- When `sudo -n` can't turn SleepDisabled off again, the cup stays filled, as the Mac does stay awake, and the caption says it still won't sleep; the next click turns it off through macOS's prompt, which removes the rule too. At a countdown's end the Mac then doesn't sleep.
- While the prompt shows, a click there puts neither the strip nor the window away.

## Low battery
- On battery at 15% or less, in Stay awake or with the lid closed, the countdown covers the window; the shell opens the window for it.
- It never takes the place of another feature's cover, as keyboard cleaning's lock screen: it waits, and the next battery or heat notification tries again.
- It says "Battery below 15%" and "Your Mac sleeps in 10 s", counting down each second, with «Cancel».
- No Cancel within 10 s: the mode goes back to Standard, SleepDisabled and the assertion go, then the Mac sleeps (`pmset sleepnow`).
- Cancel: the mode stays, the window closes, and the countdown comes again at 10% ("Battery below 10%") and at 5%, then no more.
- Plugged in, the alarms start over at 15%, and a battery's countdown under way ends.
- The battery is read from IOKit's power-source notifications, never polled.

## Heat
- With the lid closed mode on, as the thermal state turns critical, the same countdown comes, titled "Your Mac is running hot".
- A hot spell counts as seen only once its countdown starts: one that comes during a battery's countdown, or under another cover, counts down at the next notification.
- After Cancel it comes again only once the Mac cools and turns critical again.
- In Stay awake heat brings no countdown.

## Always back to Standard
- At launch the mode is Standard. SleepDisabled that Vortex turned on and a crash or a force quit left on (its record, data.md) goes off before any feature starts, in safe mode and with Stay Awake stopped after a crash too; it starts again as it starts.
- Only what Vortex turned on goes off: a SleepDisabled set outside Vortex has no record and stays, the rule in place or not. Lid-closed mode that finds it on already writes no record and leaves it on at Standard.
- When the utility stops (turned off, removed, paused) the mode goes back to Standard: SleepDisabled off if lid-closed mode was on, the assertion gone, a countdown ended without sleep.
- At quit, while Vortex has SleepDisabled on, it goes off in the quit's own turn (Platform's `OwnSleepDisabled`); an undo that fails leaves the record for the next launch. The assertion ends with the process.
- A switch that lands after the utility stopped turns SleepDisabled off again.
- The mode is never saved.
