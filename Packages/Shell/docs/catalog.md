# Catalog

## What runs
- A feature or a utility (`FeatureKind`) runs only once added: its start, views, onboarding step, notch indicator, tab shortcut, utility actions with their shortcuts and its buttons in Home's dock. Of one not added the shell reads only its description.
- Home is built in: always added and running, safe mode included, never stopped after a crash, never in the catalog or on the Features page.
- An added feature doesn't run before the user chooses features (a fresh install), while the maintainer pauses it (`suspension`), after a crash stopped it, or in safe mode until started.
- However what runs changes, a feature that stops gets `setEnabled(false)`, leaves the sidebar, frees its tab shortcut and its utility actions' shortcuts and hides its notch indicator; one that starts gets `setEnabled(true)`. One that goes online (`internetAccess`) has its hosts allowed in `InternetGate` right before it starts and taken back right after it stops, which cancels its requests in flight: at launch nothing else is allowed.

## The onboarding's Features page
- Right after Welcome, while the onboarding isn't completed: every feature but Home, the paused ones and those that go online, then the utilities under "Utilities", the recommended ones checked; a check adds it, an uncheck removes it, without a trial. A row names the permissions the feature needs but the optional ones, and Internet for one that goes online; its one line wraps to a second rather than being cut.
- The features stand in groups: on a Mac in a country some are made for (`country`; how the shell finds it: contracts.md) those first, under the country's label; those for a program they work with (`companion`), each program's under its label, as "For Claude"; the others under "For everyone", which comes before the group of a program this Mac doesn't have. An empty group doesn't show.
- On such a Mac, the country's features that go online are offered too, but one made for another country or for none stays off the page: the user adds it from its catalog page, where it shows the hosts.
- The country's features, and those whose program has its command on this Mac (`companion`), are checked as the onboarding comes to the page, only while the features aren't chosen yet (`featuresChosen`), so nothing starts before the user leaves the page. The shell looks for the program once, as an onboarding not done yet launches: for its command, else for its app, which moves the group up but checks nothing. What it finds once the user is on the page checks nothing either.
- The footer counts the checked features, says that Vortex adds itself to the program checked ones work with ("Next, Vortex adds itself to Claude Code"), and names the permissions the next pages ask for; leaving the page with Next, or closing the onboarding, starts the checked ones and connects those of a program to it (onboarding.md).

## The catalog
- The puzzle-piece icon above Settings opens the catalog in the large window.
- The icon has a dot while a feature or a utility is new, stopped after a crash, or waiting in safe mode.
- Added comes first, in the user's order, then Can add, the recommended ones first, both of features: one without a tab (`TablessModule`, as Agents) stands with them here, in Settings › Features and on the Features page; an empty section doesn't show, and with nothing to add the catalog says "Everything is added".
- "Utilities" comes last: every utility, added or not, in the user's order, each a compact row in one card: symbol, name, one line, its badges, and a switch at the end. On, the switch adds it as Add does (saved at once, a trial, the list stays; one with a setup step not done goes to its page); off, it removes it as Remove does, with Undo. A paused utility's switch doesn't move.
- A card: symbol, name, one line, and the badges Recommended (Can add only), New, Beta, whom it is made for (its `country`'s label, as "For Ukraine", and its `companion`'s, as "For Claude"), Internet (it goes online), Stopped or Paused, on as many lines as they need, the cards of a section as tall as the tallest; an added card has the yellow dot of a permission that is off.
- Coming into the catalog marks every feature seen; the new ones keep "New" until the user leaves it.
- In safe mode the banner shows on top with "Start All", and an added card that waits has "Start".
- A card or a utility's row opens its page; Esc on a page goes back to the list, on the list it closes the window.

## A feature's page
- The looping preview without sound, paused while the window is closed (its still with Reduce Motion, read off the main thread with the symbol until it's there; the symbol without either); Beta, its country and its program beside its name; the details; what it needs: its permissions, an optional one marked "Optional", and for one that goes online Internet, with what it does there and each host with its note; what it keeps and who made it.
- Not added: Add, and right above it, for a feature that goes online, "Adding it lets Vortex connect to the internet: <hosts>", and for one that works with a program "Adding it adds Vortex to Claude Code's settings." Added: Open (none without a tab, where Settings is the primary button once the feature's own setup step is done), "Add to Home" while none of the feature's widgets is on Home ("✓ On Home" once one is, neither without widgets), Settings (the feature's own page in Settings › Features, hidden while it doesn't run) and Remove. Paused: "Temporarily Unavailable" with the maintainer's reason. Stopped: Try Again and Remove. Waiting in safe mode: Start.
- Add saves at once, starts the feature on a trial and makes its tab, if it has one, the one the window opens on next; the window stays on the page. One that works with a program (`companion`) is then connected to it by itself: "Connecting Claude Code…" stands under the buttons until its own step says there what came of it. Undo does the same.
- "Add to Home" that finds no room keeps the button and shows "No room on Home" and "Remove a widget or choose a smaller size in Home's editor." under the buttons, until the page is left, a widget of the feature gets on Home, or Home has room for it again, as when another widget goes.
- An added feature whose own setup step isn't done shows that step on its page, under its buttons; done, it says there what came of it until the page is left.
- Once added, a feature's permissions show as on its settings page: one that is off with the yellow mark, its tooltip and "Turn on", but for an optional one; one granted for the next launch with "Works after restart" and "Restart Vortex".
- Remove saves at once, stops the feature (one that works with a program also where a crash had stopped it, as it is still in there), leaves its tab and shows "<Name> removed · Undo" for 5 s; a permission page only it asked for closes, the blocking page stays. What it couldn't take back outside Vortex (`leftovers`) stands under the buttons, with the command that does and Copy, until it is added again.
- Files given to Vortex while no running feature takes them open the page of the one that would, with "Add <Name> to keep files"; once it runs it gets all that came meanwhile (until Vortex quits).
- A feature not added that keeps data (rows in the database, its settings file, or its folder with anything in it) shows "Erase Data…", with the size of its folder and settings file when there is one; one that says it keeps nothing (no `keeps`, folder or `eraseNote`), as Screen Text, never does, not even while its Undo shows.

## Erase Data
- It asks first, in a layer over the window: what the feature keeps, its own note (`eraseNote`), and that Vortex restarts; the window stays open meanwhile and Esc cancels.
- Confirmed, the feature goes into `pendingErase`, saved at once, and Vortex restarts.
- At launch, before any feature runs, the list is emptied and saved; then each feature on it that isn't added again loses its tables `<id>_…`, migrations `<id>.…`, `<id>.json`, folder and tab shortcut, and its own `eraseData()` runs, waited for 10 s at most. Only then do the features start, those that run by then: one removed meanwhile doesn't start, one added meanwhile starts then.
- A crash during an erase doesn't repeat: the list was emptied first.

## Window sizes
- The regular window is 680×440; the catalog, its pages and a feature's tab that asks for it (`windowRequest`, as Home's editor) use the large one, 880×440; Home with the utilities dock out, the dock's, 736×440 (behavior.md); on a notch wider than 186 pt all three are wider by as much as the regular one.
- A tab that asks for the focus dims the sidebar to 35 % and makes the other tabs and their shortcuts wait; asking for the regular window gives it back, and closing the window forgets every request.
- The large window keeps the regular one's left edge, so the sidebar stays put, and grows right; it moves left only as far as the screen's visible area needs.
- The content takes a new size at once; the outline follows with the opening's spring, or at once with Reduce Motion.
- Every open starts at the regular size on an ordinary tab: the catalog is never restored.
- Going to the catalog is a deliberate open, like a click on the notch: the pointer leaving no longer closes the window. Closing the window leaves the catalog.
- A leave right after the window shrank away from a still pointer, to a smaller size or the sidebar back to one column, isn't one.
- Right-clicking a feature's icon offers "About <Name>" (its page) and "Remove <Name>"; Home has no menu. While a menu shows, the window stays open.

## Crashes and safe mode
- Every call into a feature (starting or stopping it, handing it files, making one of its views) is marked in DataFolder/launch.json while it runs.
- A crash (SIGSEGV, SIGBUS, SIGILL, SIGTRAP, SIGABRT, SIGFPE) writes a byte to crash.marker, 1 on the main thread and 2 on any other; Xcode's Stop, Force Quit, `scripts/qa kill` and a second copy taking over leave none and change nothing.
- After a crash on the main thread inside a call into a feature the next launch stops it; it stays added, Stopped, until Try Again. Calls run on the main thread, so a crash on another one is never blamed on them.
- A crash during one trial stops the tried feature; during several trials, inside Home, or in the first 15 s outside any call, it opens safe mode next launch.
- A crash after the first 15 s, outside any call and trial, changes nothing.
- Safe mode lasts one launch: only Home runs, Home and the catalog show the banner, and features start one by one (from a card or page) or all with "Start All".
- Add, Start, Try Again and Start All start features on a 15 s trial.
