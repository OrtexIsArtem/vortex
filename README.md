# Vortex

A macOS utility that lives in your MacBook's notch, or in the menu bar on a Mac without one. Hover over the notch and it opens with the tools you reach for a dozen times a day.

![A build lands in a watched folder, the notch flashes and its ear counts it; hovering over the notch opens Home with the timer in the row next to the notch, the build on the shelf and the clipboard's history; the pointer rests on the new build, its dot goes, and the closed notch shows the timer alone again](.github/media/hero.gif)

**Website:** [vortexnotch.app](https://vortexnotch.app), where short films show most features at work. **Download:** [the latest release](https://github.com/OrtexIsArtem/vortex/releases/latest).

- **Timer**: set the minutes on a drum and watch the countdown in the notch. When time is up, it plays a sound, flashes and shows a notification.
- **Clipboard**: what you copied this month, or as long as you choose, plus pinned items: text, links, images and files. Search finds them by their words, even the text in a screenshot.
- **Shelf**: put files aside and drag them out later, into any app. Unpinned files clear after a day.
- **Tasks**: press «+» in the Tasks tab, or a shortcut you set, to freeze the screen. Frame an area and press Return. You get a task with the screenshot, its recognized text and the page address from your browser.
- **Keys for Claude**: keep database URLs, API tokens and passwords in the macOS keychain. Claude Code runs commands with `{{key}}` placeholders through a local MCP server and never sees a value. A card at the notch asks you once per key per session.
- **Agents**, in beta: answer Claude Code from the notch. When a chat stops and waits for you, a card comes out: read what Claude wants to run and allow it, pick an answer or write your own, or open the chat. A line says when a long task is done. The button among Home's utilities lists your open chats. [See it in your browser](https://vortexnotch.app/claude-code-notch/).
- **Keyboard cleaning**: lock every key while you wipe the keyboard.
- **Screen Text**: copy text you can't select, right off the screen: a screenshot in a chat, a video frame, an error. Frame it on the frozen screen, and it's on the clipboard; the notch says how many lines. A QR code gives its link or text.
- **Stay Awake**: keep your Mac awake while the lid is open, or even with it closed, for agents and long jobs. The lid-closed mode asks for an administrator password once. On low battery, or in lid-closed mode when it runs hot, the Mac sleeps after a 10-second countdown you can cancel.

Keyboard cleaning, Screen Text and Stay Awake are utilities, tools that do one thing. Their buttons wait behind the utilities button, at the end of Home's top row until you move it. Keyboard cleaning and Screen Text can each have a shortcut. Turn them on or off in **Features**.

Two features for Ukraine, in beta, go online once you add them (in Ukrainian: [vortexnotch.app/uk/tryvohy-i-svitlo](https://vortexnotch.app/uk/tryvohy-i-svitlo/)):
- **Air Alerts**: a map of Ukraine by alert level, and the status of your area, from the official Ukraine Alarm data. Your area can be an oblast, a raion or a hromada. In its settings, you can have the notch show an alert over your area while it lasts, and a notification tell you when it starts and ends. It isn't an official warning system: follow the sirens and the official Air Alert app.
- **Power Outages**: today's and tomorrow's schedule for your region and queue, in 18 regions, half-hour by half-hour, with the time to the next change. It comes from the operators' own pages and open mirrors of them. The notch and a notification can warn you 10 minutes before the power goes off.

<table>
  <tr>
    <td width="50%"><b>Timer</b><br><img src=".github/media/timer.gif" alt="Start on Home, then the countdown runs in the closed notch"></td>
    <td width="50%"><b>Clipboard</b><br><img src=".github/media/clipboard.gif" alt="Each copy appears as a card in the Clipboard tab, newest first, a screenshot among them; a search for build finds a note by its text and the screenshot by the words on it"></td>
  </tr>
  <tr>
    <td><b>Shelf</b><br><img src=".github/media/shelf.gif" alt="Two builds land in a watched folder, the notch flashes for each, and the Shelf tab holds both"></td>
    <td><b>Tasks</b><br><img src=".github/media/tasks.gif" alt="An illustration from the website: a frame on a chat becomes a task, found later by the text in its picture"></td>
  </tr>
  <tr>
    <td><b>Keys for Claude</b><br><img src=".github/media/keys.gif" alt="Claude Code wants the github key: a card comes out of the notch with the folder and the whole command, and goes back once Allow is pressed"></td>
    <td><b>Keyboard cleaning</b><br><img src=".github/media/keyboard.gif" alt="Home's utilities button puts its strip out; the keyboard button there locks every key, keys light up as a cloth passes, and Turn the keyboard back on unlocks them"></td>
  </tr>
</table>

Vortex speaks English and Ukrainian, and follows light and dark mode.

## Features and Home
During setup you choose your features, with the recommended ones checked. Add or remove any of them later in **Features**, the puzzle piece in the sidebar. A feature you haven't added doesn't run, and Vortex asks for no permission on its behalf. A removed feature keeps its data until you erase it with **Erase Data…** on its page.

Home is a 4×2 grid of widgets that you lay out yourself, with room for one more in the row next to the notch. To open the editor, hold a widget by its title for half a second, or press the pencil: the last button behind the utilities button, or that button itself while you have no utility. In the editor:
- Drag a widget, and the others make room.
- Drag the utilities button anywhere on Home, even over a widget.
- Click a widget to see its feature's widgets in the panel on the right.
- Pick a feature in the panel to add its widgets or change their size.
- Remove a widget with its **−**.
- Press **Done** to keep the changes, or **Cancel** to leave Home as it was.

![The utilities button puts its strip out and its pencil opens Home's editor; a drag swaps the clipboard and the shelf, a smaller size in the panel makes the shelf half as tall, and Done keeps the layout](.github/media/home.gif)

To build a feature or a widget of your own, see [CONTRIBUTING.md](CONTRIBUTING.md) and its [step-by-step guide to widgets](CONTRIBUTING.md#make-a-widget-for-home).

## Privacy
The core features work without the internet. No analytics, no update checks, no accounts. A feature that needs the internet, such as Air Alerts, says so before you add it, and its page lists where it connects. Your data stays in `~/Library/Application Support/Vortex` and your secrets in your login keychain. Text recognition runs on your Mac. Vortex listens in two places, both only on this Mac: Keys' MCP server for Claude Code, on the loopback interface and with a token, and a socket file for Agents, which only your account can open. It runs `claude` only to connect itself, to check or undo that, and to list your open chats.

## Permissions
On first launch, Vortex walks you through the permissions it can use. Every one of them is optional.

| Permission | Used for |
| --- | --- |
| Notifications | the timer's end, and, if you turn them on, alerts over your area (Air Alerts) and outages ahead (Power Outages) |
| Accessibility, called Device Control and Data Access on macOS 27.0–27.2 | keyboard cleaning |
| Screen Recording | tasks from the screen, and Screen Text |
| Automation, per browser | a task's page address; macOS asks the first time |
| Paste from Other Apps | clipboard history, only on macOS versions that ask |

A feature whose permission is off shows a yellow warning. Click it to turn the permission on.

## Requirements
macOS 14 or later, on Apple silicon.

## Install

### In Terminal
```sh
curl -fsSL https://vortexnotch.app/install.sh | sh
```
The script downloads the latest release, checks that it is signed with Vortex's certificate, puts it in **Applications** and opens it. A download made by `curl` opens without the steps below. [Read the script](site/public/install.sh) first, if you like.

### Download a release
1. Download `Vortex-<version>.zip` from [Releases](https://github.com/OrtexIsArtem/vortex/releases/latest) and unzip it.
2. Open Vortex. macOS refuses to open it, because Vortex isn't notarized by Apple: that needs a paid developer account. Click **Done**, or **Cancel** on macOS 14.
3. Open **System Settings › Privacy & Security**, scroll to **Security**, and click **Open Anyway** next to the message about Vortex. Confirm with your password. On macOS 14 you can instead Control-click Vortex and choose **Open**.
4. Vortex offers to move itself to **Applications**, then shows its setup. To start it with your Mac, turn on **Open at login** there, or later in Settings.

### Update
- In Terminal, run the install command again.
- Or download the new release and open it with steps 2–3 above. Vortex offers to take the old one's place in **Applications**, and the old one goes to the Trash.

**Check for Updates** in Settings › General opens the latest release in your browser.

Every release since 0.1.2 is signed with the same certificate, so macOS keeps Vortex's permissions across updates. Only the keychain asks again, as releases have no Team ID from Apple: click **Always Allow** for each key when macOS asks. A build of your own, signed with your team, avoids that too. See below.

Updating from 0.1.0 or 0.1.1, macOS asks one last time for **Screen Recording** and **Accessibility**: switch Vortex off and on in System Settings. Vortex opens Screen Recording's page by itself; Accessibility's opens from keyboard cleaning's button among Home's utilities. Each browser asks once more too.

### Build it yourself
You need Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen):
```sh
brew install xcodegen
git clone https://github.com/OrtexIsArtem/vortex.git
cd vortex
make install
```
`make install` builds a release, puts it in **Applications** and opens it. As is, the build is signed ad hoc, and macOS asks for the permissions again after each rebuild.

To keep the permissions across rebuilds, sign the build with your Apple team. A free Personal Team works:
1. Copy `Config/Local.xcconfig.example` to `Config/Local.xcconfig` and put your team ID in it. [CONTRIBUTING.md](CONTRIBUTING.md) shows how to find it.
2. Run `make open`, and build once in Xcode (⌘B). Xcode then creates your signing certificate.
3. Run `make install`.

For daily use, prefer `make install` over a Run in Xcode: a debug session ends when the Mac sleeps for a while, and the app with it.

## Claude Code
Add **Keys** for your keys in Claude's commands, **Agents** to answer Claude from the notch, or both. Check them during setup, or add them later in **Features**: Vortex connects them to Claude Code by itself. A chat that was open before may join only after Claude restarts.

For Keys, Vortex adds its local server to Claude Code, which then lists your keys by name and can use them in commands. You can also add it by hand: open **Keys**, press **Copy**, and run the command once in Terminal.

For Agents, it adds a small plugin of its own.

Remove Keys or Agents in **Features**, and it leaves Claude Code too. If you have deleted Vortex already, run these in Terminal:
```sh
claude mcp remove --scope user vortex
claude plugin marketplace remove vortex-local
```

**Stay Awake** leaves something too, if you gave it the administrator password: a small file that lets sleep be turned on and off without one. **Remove permission** in its settings deletes it; without Vortex, run `sudo rm /etc/sudoers.d/vortex-stay-awake-$(id -u)` in Terminal.

## License
Copyright © 2026 Artem Pronenko.

Vortex is free software under the [GNU General Public License, version 3 only](LICENSE) (GPL-3.0-only). You may use, study, change and share it. If you share it, changed or not, share its source code too, under the same license. It comes with no warranty. Vortex 0.2.1 and earlier were released under the MIT license.

Release downloads include the licenses of the open-source packages Vortex uses, and the credits of the data a feature bundles.

Air Alerts' map is based on "Ukraine – Subnational Administrative Boundaries" (COD-AB) by the State Scientific Production Enterprise "Kartographia" and OCHA Ukraine, published by OCHA on the [Humanitarian Data Exchange](https://data.humdata.org/dataset/cod-ab-ukr) under [CC BY 3.0 IGO](https://creativecommons.org/licenses/by/3.0/igo/). It is simplified and reprojected for Vortex; no endorsement by OCHA or the United Nations is implied.
