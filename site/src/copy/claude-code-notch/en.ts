// Every word on Claude Code's page (/claude-code-notch/) but its head and its questions: those are in its file among the
// guides (content/pages/en/claude-code-notch.md), as every page's are. A translation sits next to this file, shaped like it.
// Nothing here says more than the app's docs do (Packages/Features/Agents/docs, Packages/Shell/docs/cards*.md): the tests hold
// its numbers and the app's own words to them (lib/agents-page.test.ts).

export const en = {
  /** The app's own words on the cards, letter for letter, from the string catalogs of its Agents and its Shell. In a language
   * the app doesn't speak they stay English. */
  app: {
    sender: 'Claude',
    hide: 'Hide',
    openChat: 'Open chat',
    other: 'Other…',
    allow: 'Allow',
    deny: 'Deny',
    reject: 'Reject',
    answer: 'Answer',
    back: 'Back',
    send: 'Send',
    yourAnswer: 'Your answer',
    scroll: 'Scroll to read it all',
    runCommand: 'Run a command?',
    edit: (file: string) => `Edit ${file}?`,
    planReady: 'The plan is ready',
    signIn: (server: string) => `${server} asks you to sign in`,
    fiveHours: '5 hours',
    week: 'Week',
    context: 'Context',
    resetsAt: (time: string) => `Resets at ${time}`,
    resetsOn: (day: string) => `Resets ${day}`,
    chats: 'Chats',
    claudesChats: "Claude's chats",
    waits: 'waits',
    waitsFor: (time: string) => `waits ${time}`,
    worksFor: (time: string) => `works ${time}`,
    doneAt: (time: string) => `done at ${time}`,
    stoppedAt: (time: string) => `stopped at ${time}`,
    doneIn: (time: string) => `Done in ${time}`,
    signInAgain: 'Claude stopped: sign in again',
    limitUsed: (percent: number | string) => `${percent}% of the 5-hour limit used`,
    /** Beside the closed notch, the same in every language (LimitCards.swift). */
    markFiveHours: (percent: number | string) => `5h ${percent}%`,
    /** What it says under a command that does one of these. */
    hints: {
      deletes: 'Deletes files',
      administrator: 'Runs as administrator',
      skipsChecks: 'Skips the checks',
      discards: 'Discards uncommitted changes',
      runsDownload: 'Runs what it downloads',
    },
    /** The feature's page in the app, where it is added. */
    agents: 'Agents',
    beta: 'Beta',
    forClaude: 'For Claude',
    summary: 'Answer Claude Code right from the notch',
    plugin:
      'Vortex adds a small plugin to Claude Code. It tells Vortex when Claude asks, finishes or nears a limit. Nothing leaves this Mac.',
    addsTo: (program: string) => `Adding it adds Vortex to ${program}'s settings.`,
    add: 'Add',
    connecting: (program: string) => `Connecting ${program}…`,
    connected: 'Connected ✓',
    joins: 'Open chats join after Claude restarts.',
    remove: 'Remove',
  },

  /** The example cards: what the chats ask. The app's words on them are above. */
  cards: {
    label: (title: string) => `${title} An example card`,
    login: { topic: 'Fix the login tests', place: 'weather-app' },
    dark: { topic: 'Add dark mode', place: 'website' },
    docs: { topic: 'Update the docs', place: 'server' },
    push: { title: 'Push two commits?', text: 'The tests pass, everything is ready.', yes: 'Yes, push', no: 'Not yet' },
    run: { text: 'Run the login tests again' },
    theme: {
      title: 'Which theme comes first?',
      system: { title: 'The Mac’s own', detail: 'Light by day, dark by night' },
      dark: { title: 'Always dark', detail: 'With a switch in the footer' },
    },
    readme: { before: 'Needs Node 18.', after: 'Needs Node 22 or later.', result: 'The README names Node 22 now.' },
    whole: { text: 'Test, build and open the pull request' },
    layout: {
      topic: 'Weekly forecast',
      place: 'weather-app',
      title: 'Which layout for the week?',
      list: { title: 'A list', detail: 'One day under another, easy to scan' },
      columns: { title: 'Columns', detail: 'The whole week side by side' },
      curve: { title: 'A curve', detail: 'The temperature as one line' },
    },
    checks: {
      topic: 'Set up the release',
      place: 'server',
      title: 'What should run before each release?',
      types: { title: 'Types', detail: 'tsc over the whole project' },
      tests: { title: 'Tests', detail: 'All of them, about four minutes' },
      size: { title: 'Bundle size', detail: 'Stops at 180 KB' },
    },
    words: {
      topic: 'Rename the settings',
      place: 'website',
      title: 'What should the new page be called?',
      preferences: 'Preferences',
      settings: 'Settings',
      draft: 'Account. Keep the old address too, it is in our emails',
    },
    plan: { topic: 'Speed up the search', place: 'website', text: 'Search as you type, from a small index' },
    long: { text: 'Rename every icon, 312 files' },
    signIn: { server: 'calendar', text: 'To see when the team is free' },
    done: 'All 48 tests pass.',
  },

  /** What the page says once a card is answered: what the chat gets, and what Claude does then. */
  gets: {
    answer: (words: string) => `The chat gets “${words}” and goes on.`,
    allow: 'Allowed, this once. Claude runs it.',
    deny: 'Denied. Claude doesn’t look for another way, and asks what you want.',
    reject: 'Rejected. Claude stops, still in plan mode.',
    open: 'This opens the chat.',
    openPlan: 'This opens the chat. You approve the plan there.',
    hide: 'Put away. It waits in the notch.',
    and: ' and ',
  },

  sections: [
    { label: 'Answers', href: '#answers' },
    { label: 'Chats', href: '#chats' },
    { label: 'Limits', href: '#limits' },
    { label: 'FAQ', href: '#faq' },
  ],

  hero: {
    sub: 'When a chat stops and waits for your input, a card comes out of your MacBook’s notch. Read it, click an answer, and Claude goes on.',
    meta: 'Vortex is free and open source. For\u00a0macOS\u00a014 or later, on Apple\u00a0silicon.',
    note: 'An example chat. The card’s buttons work.',
    works: 'Claude works',
    waits: 'Claude waits for you',
    seconds: (count: number | string) => `${count} sec`,
    /** What Claude does after each answer. */
    after: {
      yes: 'Claude pushes the commits',
      no: 'Claude leaves them for now',
      allow: 'Claude runs the tests',
      deny: 'Claude asks what you want',
      system: 'Claude follows the Mac’s theme',
      dark: 'Claude makes it dark',
      write: 'Claude reads your words',
      open: 'This opens the chat',
      hide: 'It waits in the notch',
    },
    pause: 'Pause the example',
    play: 'Play the example',
  },

  hour: {
    title: 'Claude Code waits for your input.',
    titleQuiet: 'You’re in another window.',
    text: 'It works for minutes, then needs a permission or an answer, and stands still until it has one. Here is an hour with three chats.',
    /** While the page scrolls through it; without scripts or with Reduce Motion, the other one. */
    textLive: 'Click the answers at the notch, or just scroll.',
    textStill: 'First as it went, then with every answer given at the notch.',
    waits: 'In this example it waits',
    unit: 'minutes for an answer',
    unitStill: 'minutes, answered at the notch',
    start: 'Three chats start. Each will stop to ask.',
    asks: [
      'Claude wants to run a command. All of it stands on the card.',
      'Another chat has a question. Pick an answer.',
      'The first chat is ready to push. Yes, or not yet.',
      'It wants to change a file. You see what goes and what comes.',
    ],
    answered: 'Answered. The chat goes on.',
    over: (time: string) => `The same work is done. Without the card it was ${time}.`,
    again: 'Play it again',
    minutes: (count: number) => `${count} min`,
    note: 'An example hour, drawn by hand. Yours depends on how often it asks and how soon you answer.',
    /** The strip in words, for those who don’t see it. */
    told: {
      works: (minutes: number) => `works ${minutes} minutes`,
      waits: (minutes: number) => `waits ${minutes}`,
      chat: (name: string, parts: string, end: string) => `${name}: ${parts}, done at ${end}.`,
      sum: (before: number, after: number, end: string) =>
        `${before} minutes of waiting in all. With each question answered at the notch in half a minute it is ${after}, and the last chat is done at ${end}.`,
      answered: (minutes: number | string) => `Answered. In this example Claude now waits ${minutes} minutes in all.`,
    },
  },

  answers: {
    title: 'The whole question is on the card.',
    titleQuiet: 'The answer goes to the chat.',
    text: 'The chat’s name and folder stand at the top, so you know who is asking. Nothing is ever answered without your click or your Return.',
    read: {
      title: 'Read all of it. Then allow.',
      text: 'A permission prompt shows the whole command, or every line of a change, word for word. Allow stays grey until you have seen the last line, and it counts for this one call.',
      tryIt: 'Scroll this one to its end. The last line merges the pull request.',
      hints: 'Under commands like these the card adds a warning. A hint, not a guard.',
    },
    pick: {
      title: 'Pick an answer.',
      text: 'Claude’s questions come with their options and what each one means. If it drew an example, you see it as you point. Up to four questions at once, a card each.',
    },
    several: {
      title: 'Or several.',
      text: 'Where more than one may be chosen, tick them and press Answer. Claude goes on with all of them.',
    },
    say: {
      title: 'Or say it in your own words.',
      text: 'None of them fits? Other… opens a line to write in. Return sends it to the chat, letter for letter. The eyes read along.',
    },
  },

  later: {
    title: 'Not now?',
    titleRest: 'It waits.',
    back: 'Bring the card back',
    facts: [
      {
        title: 'It folds by itself.',
        text: 'After 20 seconds, or at once when you press Hide. Two eyes stay in the notch, and a click on them brings the card back. Try it.',
      },
      {
        title: 'It holds back while you type.',
        text: 'The card comes out in a pause, and your keyboard stays where it is. Only Other… takes it, while you write.',
      },
      {
        title: 'It comes when you’re there.',
        text: 'Away from the Mac, the card waits until you’re back. Already in that chat? Then it doesn’t come out at all.',
      },
    ],
  },

  chats: {
    title: 'Which chat is waiting?',
    titleQuiet: 'One card lists your open chats.',
    text: 'Several Claude Code sessions at once? The ones that wait for you stand first, then the ones at work, then the rest.',
    /** `button`: its name in the app. */
    open: (button: string) =>
      `The button “${button}” among Home’s utilities brings the list out, or a shortcut you set. A click on a chat brings out its card. If it has none, the chat opens in the Claude app, or your terminal or VS\u00a0Code comes forward.`,
  },

  news: {
    title: 'Done, stopped, near a limit.',
    titleQuiet: 'One line passes and is gone.',
    text: 'None of these needs an answer, so there is no card. A line comes out under the notch and goes by itself.',
    done: {
      title: 'A long task is finished.',
      text: 'The line passes for 3 seconds, without a sound, after tasks over 5 minutes. Change that to any task, 1 or 10 minutes, or never.',
    },
    stopped: {
      title: 'Something stopped it.',
      text: 'An error stays for 10 seconds and says what it is: sign in again, a payment problem, overloaded servers.',
    },
    limit: {
      title: 'A limit is near.',
      text: 'The notch says so once, for 6 seconds. Then a small mark stands beside it while Claude works.',
    },
  },

  limits: {
    title: 'At the bottom of every card: how much of your limits is used, and how full this chat is.',
    /** At a tick on the bar: where the notch says so by itself. */
    tick: (percent: number) => `${percent}%`,
    ticks: 'At the tick the notch says so by itself. You can move both, from 50% to 95%.',
    note: 'Example numbers. The real ones come from Claude Code itself, and when they are over 10 minutes old the card says so.',
  },

  notices: {
    title: 'Claude Code can notify you.',
    titleQuiet: 'The card lets you answer.',
    rows: [
      { name: 'Ghostty, Kitty, iTerm2', text: 'A macOS notification. In iTerm2, once its alerts are on.' },
      {
        name: 'Terminal, Warp and others',
        text: 'Nothing, or a flash. [A hook you write yourself](https://code.claude.com/docs/en/hooks-guide) can show a notification.',
      },
      { name: 'VS\u00a0Code', text: 'A notification, once you turn on a setting that is off by default.' },
      { name: 'The Claude app', text: 'Its own notifications for questions, permissions and finished tasks. A permission’s has Allow once.' },
    ],
    ours: {
      name: 'With Vortex',
      text: 'The question itself, with the buttons that answer it. In the Claude app and in a terminal; it hears VS\u00a0Code too.',
    },
    note: 'What each does by itself, as of December 2026.',
  },

  stays: {
    title: 'Some answers stay in the chat.',
    titleQuiet: 'The card takes you there.',
    plan: { title: 'A plan', text: 'Reject it at the notch. To approve it, open the chat.' },
    long: { title: 'Too much for a card', text: 'Over 200 lines, say. Deny it at the notch, or open the chat. There is no Allow for what the card can’t show whole.' },
    signIn: { title: 'Forms and sign-ins', text: 'The card says what waits, and opens the chat.' },
    rest: [
      { name: 'A tab in your terminal', text: 'The card brings the terminal forward. You find the tab.' },
      { name: '`claude -p`, scripts, `claude --bg`', text: 'Not heard at all: nobody sits there to answer.' },
    ],
  },

  setup: {
    title: 'Nothing to paste.',
    titleQuiet: 'Nothing leaves your Mac.',
    /** Where the chats run, and what is between them and Vortex. */
    homes: ['Claude app', 'Terminal', 'VS\u00a0Code'],
    socket: 'a file only your account can open',
    mac: 'Your Mac',
    figure: 'Your Mac: chats in the Claude app, in a terminal and in VS Code reach Vortex at the notch through a file on the Mac. No line leaves it.',
    /** `docs`: the feature's own, among its source; `privacy`: the landing's section on it. */
    facts: (docs: string, privacy: string) => [
      {
        title: 'Add Agents',
        text: 'That’s its name in Vortex. Choose it during setup, or later in Features. Vortex connects itself, and needs no macOS permission for it. Chats that were open before may join only after Claude restarts.',
      },
      {
        title: 'It stays with you',
        text: `What your chats say stays in memory, never in a file or a log. No account, no analytics. [More on privacy](${privacy}).`,
      },
      {
        title: 'Take it out',
        text: `Remove Agents in Features, and its plugin goes with it. The source is open under GPL\u20113.0, so you can [read what it does](${docs}).`,
      },
    ],
    /** `keys`: the guide on keys that Claude uses without seeing them. */
    note: (issues: string, keys: string) =>
      `Agents is in beta. Is something off? [Tell us on GitHub](${issues}). Vortex can also let Claude [use your keys without seeing them](${keys}). Vortex isn’t made by Anthropic.`,
  },
} as const;
