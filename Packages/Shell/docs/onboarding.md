# Onboarding

## When it shows
- At launch, after the first status read, an onboarding that isn't completed opens at its saved page; a fresh install, or one from a release without the onboarding, opens at Welcome.
- It lives in its own standard window, centered on the pointer's screen, about 560×620 pt, with only a close button, never in the notch window; there ⌘Q quits Vortex, Esc closes only a single page and Return presses the page's main button.
- "Start using Vortex" completes it: the button of its last page, Done or the page before it; Skip on a last step does too. The window goes and the notch window opens once, on the pointer's screen; as that closes, a line at the notch says for 6 s what was connected, "Claude Code is connected" (cards.md), if all of that program's features are. After that no launch shows the onboarding unless Vortex is blocked.
- Closing it (close button or ⌘W) hides it and keeps the page. Whenever it isn't completed, blocked or not, the menu bar icon shows, even if hidden, and its menu has "Continue setup", which closes the notch window and reopens it at the saved page, even over a single page.
- When System Settings quits, a page that shows comes to the front in the window, and for 1 s goes back over the app macOS brings forward in its place each time that app takes the front back; never over an app the user switches to.

## Pages
- Order: Welcome, Features (catalog.md), Basics, Accessibility, Screen Recording, Paste from Other Apps, the running features' own steps, a program's page where one of its features couldn't be connected, Done, which Next and Skip reach only while a needed permission is off or waits for a relaunch. Else the page before it is the last: its Next reads "Start using Vortex", and a step's Skip keeps its name.
- Only permissions that added features and utilities need get rows and pages, so Accessibility's only while keyboard cleaning is added; one macOS doesn't ask for (`notNeeded`) gets none, nor one that only optional needs want (`isOptional`), which no configuration makes required.
- A saved page that no longer exists resumes at the next page in order, else Done; a launch that would resume at Done with nothing left to do there completes the onboarding, and "Continue setup" shows Done.
- Welcome: a galaxy bursts out of a spark from the notch and winds in to two eyes, as long as the window can be seen; only the eyes follow the pointer. "Vortex", three lines and "Get started" are there after 2.8 s; that takes the galaxy back into the notch, 0.85 s, before the next page. A dark backdrop in both appearances. With Reduce Motion: a still picture, and no wait.
- Basics: the Notifications row and "Open at login". macOS shows its notification only to Vortex's first request: after that "Turn on" the hint about it shows until the notification is answered, allowed or denied, or the status changes, for 15 s at most; a later one, as after a deny, opens System Settings without the hint.
- "Open at login" shows on for a fresh install, and the real state for one that set it up before; in release builds the user's choice is applied on leaving Basics, never while it shows. Afterwards the switch shows and sets the real state.
- A hard page: the reasons of every feature that needs it, the drawn System Settings mock, and the "Turn on" checkbox; Screen Recording and the pasteboard add the relaunch note.
- The mock's pointer and switch move by Core Animation: the page uses no CPU while it shows. No text is cut short: a page too long for the window scrolls.
- The mock names the panes as this Mac's System Settings does, read once at launch: in the system's language, which may not be Vortex's, and for its macOS version ("Screen Recording" before macOS 15). A breadcrumb with a name macOS doesn't give is Vortex's own, macOS 26's names in Vortex's language.
- Done, "Almost ready" until nothing is left: a row per needed permission with ✓, ↻ or the warning; a row that is off opens its page, and Next or Skip there comes back while something is left; the notifications row opens Basics.
- Done's hint names the notch only while a notch display is connected, by hover when Open on hover is on, else by click; then the menu bar icon while it shows, otherwise the "Open Vortex" shortcut if one is set.

## Checkboxes, Skip and Next
- Every checkbox shows what macOS says; before the first read it shows no state, and Skip and Next are hidden.
- Clicking a checkbox that is off asks macOS through `PermissionsClient.request`; clicking one that is on, ↻ included, does nothing.
- After "Turn on", more clicks on it do nothing until the status changes or, for notifications, macOS's prompt is answered; for 2 s at most (15 s for notifications).
- Next works only when every permission on the page is on; Skip shows only while one is off and none of those is required.
- A required permission that is off shows "Required": no Skip, Next disabled, and Done's final button disabled. One that can be skipped shows "Optional" while it is off, with Skip beside the disabled Next.
- A step shows the feature's film from the catalog (catalog.md), as wide as the words, above its setup; once both don't fit, as with an error, the film is gone until the next page. It has Skip until the feature marks it done, then only Next.
- What works with a program (`companion`) is connected to it by itself as it starts, so once the Features page is left: one after another, while the person goes on; who writes into the program's own files at the same time takes turns (Platform's ClaudeCodeClient). Nothing waits for it, and nothing stops it. While that goes on, or once it is done, it has no page.
- One that couldn't be connected by then brings a page for all of that program, in the place of the first of them, named as the program is and with that one's film; so does one of which nobody knows after a relaunch. Beside each stands its line from the catalog, a spinner while it connects, ✓ once it is, or why it couldn't, until the next try is over. "Try again" connects those that aren't yet. The page and Skip stay until all are connected, then Next.
- Navigation buttons ignore clicks for 300 ms after each page change.

## Restarts
- Opening the pasteboard's pane marks it "Checked after restart" (↻): Next works and Done shows ↻.
- A page with a permission that works only after a relaunch shows "Restart now"; Vortex comes back on the same page. So it does after System Settings' «Quit & Reopen»: Vortex opens itself again, as System Settings does only while it still runs.
- Done's button reads "Restart and start" while something waits for a relaunch; after it Done shows again only with something still off. Vortex relaunches at most once per onboarding; any relaunch clears the pending checks.
- Once a relaunch is asked for, no other navigation or final button is taken until Vortex is gone.

## The single page
- A feature's request, or an update that dropped a permission (behavior.md), shows that permission's page in the same window, with Close instead of Skip and Next; an optional need's page too, with the reasons of every feature that needs it.
- A request only brings the onboarding to the front while its page has that permission's checkbox (Basics' notifications, a hard page's own); otherwise the request gets a single page, in the onboarding's place while it shows, and the saved page stays.
- A new request switches the single page to the latest permission.
- On a grant it shows ✓ and closes after 1.5 s, the pasteboard's too, which then reads `notNeeded`; turned off again within those 1.5 s, it stays open with the checkbox off. A grant that waits for a relaunch offers "Restart Vortex" and "Later".
- "Restart Vortex" and "Restart to check" reopen the page once after the relaunch.
- After Close the app that was in front gets the front back, once no page of an update is left to show.

## Blocked
- While a required permission is off, every entry point (hover, notch and ear clicks, the menu bar icon, its menu, the shortcuts, files dragged onto the notch) opens the blocking page instead of the notch window, which closes.
- Before completion that is the onboarding, jumped to the first page with a missing required permission, also from "Continue setup"; after it, the single page of that permission, with Close only.
- It opens by itself at launch, before a page waiting for that relaunch, and whenever Vortex becomes blocked after it.
- A hover shows the blocking page without activating Vortex; entry points used before the first status read wait for it.
- On the grant the blocking page shows ✓, then the next missing required page, or closes.

## The guide panel
- System Settings in front within 10 s of "Turn on" (once per click) turns the window into a 340×300 panel next to System Settings: right of it, left of it, or bottom right of its display.
- It holds the title, a smaller mock, the live checkbox and "Back"; it never takes focus and has no close control.
- It turns back into the window, in front, on the grant, on "Back" or when System Settings quits; it hides while another app is in front.
- "Continue setup", a blocked entry point or a request for the panel's own permission brings a showing panel forward as a panel; a request for another permission closes the panel and shows that permission's single page. A panel that hid behind another app turns back into the window, in front.
- Back on the page with the permission still off, at once on a page an update opened, and at once on any page of Accessibility or Screen Recording that macOS granted under an earlier version (a new signature drops them while System Settings still shows Vortex on): "Already on in System Settings? Turn it off and on again.", with the pane button. Accessibility and Screen Recording add "Not in the list? Click + and choose Vortex.": the other panes have no +. For the pasteboard only after a relaunch still reads it off: before one, its page says "Checked after restart" and offers "Restart to check".
