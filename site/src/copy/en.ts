// Every word on the page, in one place, so a translation can sit next to it.

/** The line under the name, on the page and in the social preview (og/card.mjs), whose alt text says it too. */
const tagline = "Your MacBook's notch, put to work.";

export const en = {
  meta: {
    title: 'Vortex — Free, Open-Source Notch App for Mac',
    description:
      'Free, open-source notch app for MacBook: a focus timer, clipboard history, a shelf for .ipa and .apk builds, OCR screen tasks and text, keys for Claude Code.',
    imageAlt: `A galaxy of white dots with two eyes in its middle hangs from a MacBook notch, and under it, “Vortex” and “${tagline}”`,
  },
  skip: 'Skip to content',
  menu: {
    home: 'Vortex home',
    nav: [
      { label: 'Features', href: '#features' },
      { label: 'Privacy', href: '#privacy' },
      { label: 'Open source', href: '#open-source' },
      { label: 'FAQ', href: '#faq' },
    ],
    navLabel: 'Sections',
    open: 'Menu',
    github: 'GitHub',
    download: 'Download',
    language: 'Language',
  },
  notch: {
    open: 'Open the Vortex demo',
    close: 'Close the Vortex demo',
    window: 'Vortex demo',
    hint: 'Point at the notch',
    hintTouch: 'Tap the notch',
  },
  hero: {
    /** What it is, then what it runs on. */
    about: 'Free, open-source notch app for\u00a0Mac · macOS\u00a014+ · Apple\u00a0silicon',
    wordmark: 'Vortex',
    tagline,
    lead: 'A timer, clipboard history, a shelf for files, tasks and text from your screen, and keys Claude Code can use without seeing them. Add only what you need and lay out Home your way. One hover away.',
    download: 'Download for Mac',
    star: 'Star on GitHub',
    note: (version: string) => `Version ${version} · Free · GPLv3 license`,
    /** The button in the corner stops the galaxy, which moves by itself, and sets it going again. */
    pause: 'Pause the animation',
    play: 'Play the animation',
  },
  timer: {
    app: 'Vortex',
    timesUp: "Time's up",
    more: '+5 min',
    dismiss: 'Dismiss',
    paused: 'Paused',
    title: (clock: string, paused: boolean) => `${clock}${paused ? ' · Paused' : ''} · Vortex`,
    titleUp: "Time's up · Vortex",
    left: (minutes: number) => (minutes === 1 ? '1 minute left' : `${minutes} minutes left`),
  },
  demo: {
    sidebar: ['Home', 'Timer', 'Clipboard', 'Shelf', 'Tasks', 'Keys'],
    /** The puzzle piece above Settings: the catalog where features are added and removed. */
    features: 'Features',
    settings: 'Settings',
    minutes: 'min',
    add5: 'Add 5 minutes',
    add10: 'Add 10 minutes',
    start: 'Start',
    pause: 'Pause',
    resume: 'Resume',
    stop: 'Stop',
    copied: 'Copied',
    drum: 'Timer length',
    drumHint: 'Scroll, drag or click a tick',
    copy: 'Copy',
    /** A copied secret, read out instead of its dots. */
    hiddenItem: 'Hidden item',
    shelf: 'Shelf',
    clipboard: 'Clipboard',
    /** The first of the visitor's copies there, and the app's word for a picture. */
    note: 'Ship the build before the standup',
    image: 'Image',
    /** The shelf's last tile, where files go; and the notch while one is dragged over it. */
    dropHere: 'Drop here',
    release: 'Release to put it on the shelf',
    /** Home's utilities button, at the end of its top row, and the strip it puts out at the window's right. */
    utilities: 'Utilities',
    /** The strip's buttons, by their names in the app; on the site each leads to its chapter. */
    lockKeyboard: 'Lock Keyboard',
    copyText: 'Copy Text',
    editHome: 'Edit Home',
    files: [
      { name: 'app-release.aab', kind: 'aab' },
      { name: 'Build 42.ipa', kind: 'ipa' },
      { name: 'mockup.png', kind: 'image' },
      { name: 'notes.md', kind: 'md' },
    ],
  },
  chapter: {
    /** Stops a demo that plays over and over by itself; its place then offers to play it once more. */
    pause: 'Pause the demo',
    /** Plays a clip of the app (components/Clip.astro), paused before. */
    play: 'Play the demo',
  },
  /** The first film: the notch opens. */
  open: {
    title: 'Point at the notch.',
    titleQuiet: 'Vortex\u00a0opens.',
    body: 'It grows out of the notch when your pointer gets there: the timer up top, your clipboard and files below. Move on, and it tucks itself back in.',
  },
  /** The landing's features, two in a row: the section's heading and line, a card each, and what its film shows, for whoever
   * doesn't see it. A label is the feature's name in the app, in the app's language; only Ukraine's is the page's own. */
  features: {
    title: 'Only what you need.',
    titleQuiet: 'Change it anytime.',
    text: "You pick your features when you set Vortex up, and can add or remove any later. **A feature you haven't added doesn't run**, and Vortex asks for no permission on its behalf.",
    /** From a card to the feature's own page. */
    more: 'See how it works',
    agents: {
      label: 'Agents · Beta',
      title: 'Answer Claude Code from the notch.',
      body: 'When Claude asks a question or needs your permission, a card comes out of the notch. Click an answer, and Claude gets back to work.',
    },
    ukraine: {
      label: 'For Ukraine',
      title: 'Air alerts and power outages.',
      body: "See where there's an alert right now, whether your community is under one, and when your power is due to go off and come back. Vortex doesn't replace the sirens or the official app.",
    },
    timer: {
      label: 'Timer',
      title: 'A focus timer in your notch.',
      body: 'Set the minutes, press Start, and the countdown stays in the notch while you work. When time is up, Vortex plays a sound and flashes the notch until you point at it.',
    },
    shelf: {
      label: 'Shelf',
      title: 'A shelf for files.',
      body: 'Drop files on the notch and drag them out later: into a browser, a chat or an uploader. Point Vortex at your build folder, and every new .ipa, .apk or .aab lands on the shelf by itself.',
    },
    clipboard: {
      label: 'Clipboard',
      title: 'Clipboard history, one hover away.',
      body: 'Text, links, images and files, kept for a month or as long as you choose. Click one to copy it again, or search: it finds the words in screenshots too. What password managers mark as secret is never saved to disk.',
    },
    screentext: {
      label: 'Screen Text',
      title: "Copy text you can't select.",
      body: "A screenshot in a chat, a video frame, an error: press Copy Text, frame it, and the text is on your clipboard. A QR code gives its link or text. It's all read on your Mac, by Apple Vision.",
    },
    tasks: {
      label: 'Tasks',
      title: 'Turn anything on screen into a task.',
      body: 'Press your shortcut, frame what matters and press Return. Vortex saves the picture with the app, the window title and the page address, and search finds the task by any word in it.',
    },
    keys: {
      label: 'Keys',
      title: 'Keys Claude Code can use but never see.',
      body: 'Database URLs, API tokens and passwords stay in your keychain. Claude Code writes {{name}} where a value goes, and Vortex runs the command and takes the value back out of the output. The first time a session uses a key, you allow it from the notch.',
    },
    keyboard: {
      label: 'Keyboard cleaning',
      title: 'Lock the keyboard to clean it.',
      body: "One button locks the letters, Esc, the function row, brightness and sound. The mouse and trackpad keep working, so a click brings the keyboard back. Only Touch ID and Caps Lock stay unlocked: macOS doesn't let any app lock them.",
    },
    home: {
      label: 'Home',
      title: 'Lay out Home your way.',
      body: 'Home is a grid of widgets, with room for one more next to the notch. Drag a widget, and the others make room. Pick its size, add what you use, remove the rest.',
    },
    films: {
      open: 'The pointer moves to the notch of a MacBook, and Vortex opens under it: a timer on top, the clipboard and the shelf below.',
      agents: "Claude's question comes out of the notch as a card with three answers, and a click picks one. Then Claude asks to run a command, and a click on “Allow” lets it.",
      ukraine: 'A map of Ukraine shows the raions under an air alert, then a schedule shows power outages hour by hour.',
      timer: 'The pointer starts a five-minute timer, Vortex closes, and the time left counts down beside the notch.',
      shelf: 'A picture is dragged from the desktop to the notch. Vortex opens on the shelf, and dropped there, the picture stands on it as a tile.',
      clipboard: 'The clipboard history: text, commands and a screenshot. A search for “build” finds a note and the words in the screenshot.',
      screentext: 'On a frozen screen, a frame goes around an error in a screenshot, and the notch says that three lines were copied.',
      tasks: 'A frame goes around a message in a chat, it becomes a task, and a search for “ipad” finds it.',
      keys: 'A card comes out of the notch: “Use the key deploy-token?”, with the whole command under it. The pointer clicks “Allow”, and the card goes.',
      keyboard: 'All keys are locked. The drawn ones light up as the real ones are wiped, and a click turns the keyboard back on.',
      home: "In Home's editor the clipboard and the shelf change places, and the shelf gets smaller.",
    },
  },
  copyCommand: {
    copy: 'Copy',
    copied: 'Copied',
  },
  more: {
    title: 'Fits the way you work.',
    titleQuiet: 'Notch or no notch, shortcut or script.',
    items: [
      {
        icon: 'menubar',
        title: 'No notch? No problem.',
        text: 'On a Mac without a notch, or on an external display, Vortex opens under its menu bar icon, and the timer shows next to it.',
      },
      {
        icon: 'command',
        title: 'Shortcuts you choose.',
        text: 'Open Vortex, jump to any tab or start a task with shortcuts you set. None are taken by default.',
      },
      {
        icon: 'terminal',
        title: 'From your scripts.',
        text: '`open -a Vortex <files>` puts files on the shelf without opening the window.',
      },
      {
        icon: 'utilities',
        title: 'Tools that do one thing.',
        text: 'Behind the utilities button on Home: keyboard cleaning, Screen Text, and Stay Awake, which keeps your Mac awake even with the lid closed.',
      },
      { icon: 'appearance', title: 'Light and dark.', text: "Vortex follows your Mac's appearance, or keeps the one you pick." },
      {
        icon: 'globe',
        title: 'English and Ukrainian.',
        text: "Vortex speaks both: your Mac's language, or the one you pick in Settings.",
      },
    ],
  },
  privacy: {
    title: 'Works without the internet.',
    titleQuiet: 'Your data stays on your Mac.',
    body: 'The core features work without the internet. No analytics, no update checks, no accounts. A feature that needs the internet, such as Air Alerts, says so before you add it, and its page lists where it connects.',
    facts: [
      { label: 'Your data', text: '`~/Library/Application Support/Vortex`' },
      { label: 'Your secrets', text: 'your login keychain' },
      { label: 'Text recognition', text: 'on your Mac' },
      { label: 'Two listeners', text: 'both on this Mac only: an MCP server for Claude Code, with a token, and a socket file for answering Claude Code from the notch (Agents), which only your account can open' },
      { label: 'The rule', text: 'a build check fails if network code appears outside these two and one client' },
      { label: 'Claude Code', text: 'Vortex runs `claude` only to connect itself, to check or undo that, and to list your open chats' },
      { label: 'This website', text: 'no cookies, no analytics, no third-party requests' },
    ],
    figure: {
      label: 'No analytics, no update checks, no accounts. Claude Code reaches Vortex on 127.0.0.1.',
      mac: 'Your Mac',
      internet: 'Internet',
      blocked: ['Analytics', 'Update checks', 'Accounts'],
      local: '127.0.0.1',
      claude: 'Claude Code',
      vortex: 'Vortex',
    },
  },
  openSource: {
    title: 'Free and open source.',
    titleQuiet: 'GPLv3. Read it, build it, change it. What you share stays open.',
    body: (features: number) => `Vortex is a native Mac app in Swift 6 and SwiftUI, built on The Composable Architecture. Each of its ${features} features is a module with everything of its own: its tab or its button among Home's utilities, widgets, settings, tables and docs. Delete a feature's folder and the lines that list it, and the rest still builds.`,
    commands: ['brew install xcodegen', 'git clone https://github.com/OrtexIsArtem/vortex.git', 'cd vortex', 'make install'],
    note: (readme: string) => `You need Xcode. [The README](${readme}) shows how to keep the permissions across rebuilds.`,
    code: 'Read the code on GitHub',
    contribute: 'How to contribute',
    figure: {
      label: "Vortex's features as modules: one at a time is taken out, and the rest still builds.",
      folder: 'Packages/Features',
      /** Every feature module the app ships (Packages/Package.swift, Features/Registry), by the name it shows. */
      modules: [
        { name: 'Home', icon: 'grid' },
        { name: 'Timer', icon: 'timer' },
        { name: 'Clipboard', icon: 'clipboard' },
        { name: 'Shelf', icon: 'tray' },
        { name: 'Tasks', icon: 'checklist' },
        { name: 'Keys', icon: 'key' },
        { name: 'Keyboard Cleaning', icon: 'keyboard' },
        { name: 'Screen Text', icon: 'textViewfinder' },
        { name: 'Agents', icon: 'chat' },
        { name: 'Air Alerts', icon: 'megaphoneLine' },
        { name: 'Power Outages', icon: 'bolt' },
        { name: 'Stay Awake', icon: 'cup' },
      ],
      build: 'make build',
      built: (features: number) => `Build succeeded, ${features} features`,
    },
  },
  download: {
    title: 'Get Vortex for Mac.',
    titleQuiet: 'Free. macOS\u00a014 or later, on Apple\u00a0silicon.',
    button: (version: string) => `Download Vortex ${version}`,
    meta: (version: string) => `Version ${version} · a zip from GitHub Releases · GPLv3 license`,
    firstTitle: 'Opening it the first time',
    steps: [
      "Unzip it and open Vortex. macOS refuses: Vortex isn't notarized by Apple, which takes a paid developer account. Click Done, or Cancel on macOS 14.",
      'Open System Settings › Privacy & Security, scroll to Security and click Open Anyway next to the message about Vortex. On macOS 14 you can instead Control-click Vortex and choose Open.',
      'Vortex offers to move itself to Applications, then walks you through its setup.',
    ],
    terminal: 'Or install it in Terminal, without these steps:',
    install: 'curl -fsSL https://vortex-notch.web.app/install.sh | sh',
    permissionsTitle: 'Every permission is optional',
    permissions: [
      { name: 'Notifications', use: "the timer's end, air alerts and power outages in Ukraine" },
      { name: 'Accessibility, called Device Control and Data Access on macOS\u00a027.0–\u206027.2', use: 'keyboard cleaning' },
      { name: 'Screen Recording', use: 'tasks from the screen, and Screen Text' },
      { name: 'Automation, per browser', use: "a task's page address; macOS asks the first time" },
      { name: 'Paste from Other Apps', use: 'clipboard history, only on macOS versions that ask' },
    ],
    permissionsNote: 'Vortex walks you through them on first launch. A feature whose permission is off shows a yellow warning: click it to turn the permission on.',
    phone: {
      note: 'Vortex runs on a Mac. Send yourself the link and download it there.',
      share: 'Send to my Mac',
      copied: 'Link copied',
      shareTitle: "Vortex — your MacBook's notch, put to work",
    },
  },
  faq: {
    title: 'Questions.',
    titleQuiet: 'Straight answers.',
    more: (issues: string) => `Something else? [Ask on GitHub](${issues}).`,
    /** `widgets`: CONTRIBUTING's guide to a widget for Home. */
    items: (contributing: string, widgets: string) => [
      { q: 'Is Vortex free?', a: 'Yes. Vortex is free and open source under the GPLv3 license, with no subscription and no account.' },
      {
        q: 'Does it work on a Mac without a notch, like the MacBook Neo?',
        a: 'Yes. On a Mac without a notch, or on an external display, Vortex opens under its menu bar icon, and the timer and other indicators show next to the icon.',
      },
      {
        q: 'Which Macs does Vortex run on?',
        a: "Macs with Apple silicon, M1 and later, on macOS 14 Sonoma or newer. Intel Macs aren't supported.",
      },
      {
        q: 'Does Vortex collect any data?',
        a: 'No. There are no analytics, no update checks and no accounts. Your data stays in `~/Library/Application Support/Vortex` and your secrets in your login keychain.',
      },
      {
        q: "Can I turn off what I don't need?",
        a: "Yes. During setup you choose your features, with the recommended ones checked, and you can add or remove any of them later in Features, the puzzle piece in the sidebar. A feature you haven't added doesn't run, and Vortex asks for no permission on its behalf. A removed feature keeps its data until you erase it with Erase Data… on its page.",
      },
      {
        q: 'Why does macOS refuse to open Vortex?',
        a: "Vortex isn't notarized by Apple, which takes a paid developer account. Open System Settings › Privacy & Security and click Open Anyway next to the message about Vortex. On macOS 14 you can also Control-click Vortex in Applications and choose Open.",
      },
      {
        q: 'How can Claude Code use a key without seeing it?',
        a: 'You give the key a name in Vortex. Claude Code writes `{{name}}` where the value goes and sends the command to Vortex through a local MCP server. Vortex runs it in your shell with the value from your keychain and takes the value back out of the output, so Claude gets the result, never the key.',
      },
      {
        q: 'Should I keep production keys in Vortex?',
        a: "That's your call. The value never reaches Claude, and each key needs your OK once per session. But Claude sees what a command returns, a value encoded on purpose isn't caught in the output, and while a command runs, other programs on your Mac can see the value.",
      },
      {
        q: 'How is Vortex different from NotchNook, Boring Notch and other Dynamic Island apps?',
        a: "Vortex is built around work: Claude Code's questions answered from the notch, keys it can use without seeing them, a shelf for builds and files, tasks and text from your screen, a timer and clipboard history. It's open source under GPLv3. It has no music controls or calendar. [Compare the three side by side](notchnook-alternative/).",
      },
      {
        q: 'How do I update Vortex?',
        a: "Run the Terminal command again, or download the new version and open it: Vortex takes the old one's place in Applications. Every release is signed with the same certificate, so your permissions stay; only the keychain asks again, once per key. Check for Updates in Settings › General opens the latest release.",
      },
      {
        q: 'Can I add my own feature, or a widget for Home?',
        a: `Yes. Copy \`Features/_Template\`, or \`Features/_UtilityTemplate\` for a utility, rename it and list it in the package and the registry. A feature can bring up to two widgets for Home. [CONTRIBUTING.md](${contributing}) walks you through it, and its [guide to widgets](${widgets}) step by step.`,
      },
    ],
  },
  footer: {
    tagline: "Vortex — your MacBook's notch, put to work.",
    nav: 'Project',
    github: 'GitHub',
    releases: 'Releases',
    contributing: 'Contributing',
    license: 'GPLv3 License',
    copyright: '© 2026 Artem Pronenko',
    tracking: "This site doesn't track you either. No cookies, no analytics.",
    languages: 'Languages',
  },
  guides: {
    /** The footer's list of the site's guides (src/content/pages). */
    title: 'Guides',
    /** At the end of a landing chapter, before the title of the guide it links to, with its colon. */
    read: 'Read the guide:',
    /** After a guide's title where the guide exists only in English so far. */
    inEnglish: '(in English)',
    /** The same for the page made for Ukraine. */
    inUkrainian: '(in Ukrainian)',
    /** A guide's way back to the landing, for screen readers. */
    breadcrumb: 'Breadcrumb',
    /** Above a guide's list of sections. */
    contents: 'On this page',
    updated: (date: string) => `Updated ${date}`,
    questions: 'Questions',
    /** Beside a guide's download button: its feature on film, on the landing. */
    film: 'See it in action',
  },
} as const;
