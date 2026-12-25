// Every word on Claude Code's page (/claude-code-notch/) but its head and its questions: those are in its file among the
// guides (content/pages/en/claude-code-notch.md), as every page's are. A translation sits next to this file, shaped like it.
// Nothing here says more than the app's docs do (Packages/Features/Agents/docs, Packages/Shell/docs/cards*.md): the tests hold
// its numbers and the app's own words to the app's code (lib/agents-page.test.ts). **What matters** in a paragraph is white,
// so the page can be skimmed (lib/inline.ts).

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
    answer: 'Answer',
    back: 'Back',
    send: 'Send',
    yourAnswer: 'Your answer',
    scroll: 'Scroll to read it all',
    runCommand: 'Run a command?',
    edit: (file: string) => `Edit ${file}?`,
    /** What it says under a command with `--force`. */
    skipsChecks: 'Skips the checks',
    fiveHours: '5 hours',
    week: 'Week',
    context: 'Context',
    resetsAt: (time: string) => `Resets at ${time}`,
    resetsOn: (day: string) => `Resets ${day}`,
    chats: 'Chats',
    waits: 'waits',
    waitsFor: (time: string) => `waits ${time}`,
    worksFor: (time: string) => `works ${time}`,
    doneAt: (time: string) => `done at ${time}`,
    stoppedAt: (time: string) => `stopped at ${time}`,
    doneIn: (time: string) => `Done in ${time}`,
    signInAgain: 'Claude stopped: sign in again',
    limitUsed: (percent: number | string) => `${percent}% of the 5-hour limit used`,
    /** The feature's page in the app, where it is added. */
    agents: 'Agents',
    beta: 'Beta',
    forClaude: 'For Claude',
    summary: 'Answer Claude Code right from the notch',
    keeps: 'Your settings; nothing your chats say.',
    addsTo: (program: string) => `Adding it adds Vortex to ${program}'s settings.`,
    add: 'Add',
    connecting: (program: string) => `Connecting ${program}…`,
    connected: 'Connected ✓',
    remove: 'Remove',
  },

  /** The example cards: what the chats ask. The app's words on them are above. */
  cards: {
    label: (title: string) => `${title} An example card`,
    line: 'An example line',
    login: { topic: 'Fix the login tests', place: 'weather-app' },
    dark: { topic: 'Add dark mode', place: 'website' },
    docs: { topic: 'Update the docs', place: 'server' },
    search: { topic: 'Speed up the search', place: 'website' },
    push: { title: 'Push two commits?', text: 'The tests pass, everything is ready.', yes: 'Yes, push', no: 'Not yet' },
    readme: { before: 'Needs Node 18.', after: 'Needs Node 22 or later.' },
    whole: { text: 'Test, build and update the pull request' },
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
      /** What the page writes there itself: it goes to the chat with the ticks. */
      draft: 'also a spell check',
    },
    done: 'All 48 tests pass.',
    minutes: (count: number) => `${count} min`,
  },

  /** What the page says once a card is answered: what the chat gets, and what Claude does then. */
  gets: {
    answer: (words: string) => `The chat gets “${words}” and goes on.`,
    allow: 'Allowed, this once. Claude runs it.',
    deny: 'Denied. Claude is told not to try another way, and to ask what you want.',
    open: 'This opens the chat.',
    hide: 'Put away. It waits in the notch.',
    /** The list of chats, which one calls for, waits nowhere. */
    hideList: 'Put away. The same button brings it back.',
  },

  sections: [
    { label: 'Cards', href: '#cards' },
    { label: 'Chats', href: '#chats' },
    { label: 'Setup', href: '#setup' },
    { label: 'FAQ', href: '#faq' },
  ],

  hero: {
    sub: 'When a chat stops and waits for your input, **a card comes out of your MacBook’s notch**. Read it, click an answer, and Claude goes on.',
    meta: 'For Claude Code in the Claude app and in a terminal. Part of Vortex, a free, open-source app that lives in the notch. macOS\u00a014 or later, Apple\u00a0silicon.',
  },

  /** The cards, two in a row: each plays once, as the visitor comes to it, what one does with it. */
  answers: {
    whole: {
      title: 'The whole question is on the card.',
      titleQuiet: 'The answer goes to the chat.',
      text: '**Nothing is ever answered without your click or your Return.**',
    },
    read: {
      title: 'Read all of it. Then allow.',
      text: 'The whole command, word for word. **Allow stays grey until you have seen the last line**, and counts for this one call.',
    },
    pick: {
      title: 'Pick an answer, or say it yourself.',
      text: 'Tick one or several. **Other… takes your own words**, and they go to the chat as you wrote them.',
    },
    seen: {
      title: 'See what you say yes to.',
      titleQuiet: 'A change, or a drawing.',
      text: '**Claude’s own preview stands on the card**, so you decide without opening the chat.',
    },
    change: {
      title: 'Every changed line.',
      text: 'A minus goes, a plus comes. **Allow counts for this one change.**',
    },
    look: {
      title: 'Point at an option, and see it.',
      text: 'When Claude has drawn its options, **the drawing changes as you point**. Click the one you like.',
    },
  },

  later: {
    title: 'Not now?',
    titleRest: 'It waits.',
    facts: [
      {
        title: 'It folds by itself.',
        text: 'After 20 seconds, or when you press Hide. **Two eyes stay in the notch: click them, and the card is back.**',
      },
      { title: 'It lets you type.', text: 'The card comes out in a pause, and **your keyboard stays where it is**.' },
      { title: 'It comes when you’re there.', text: 'Away from the Mac? **The card waits until you’re back.**' },
    ],
  },

  chats: {
    title: 'Which chat is waiting?',
    titleQuiet: 'One card lists your open chats.',
    text: '**The ones that wait for you stand first.** Click one, and its card comes out. Click any other, and its app comes forward.',
  },

  news: {
    title: 'Done, stopped, near a limit.',
    titleQuiet: 'One line, and it’s gone.',
    text: '**None of these needs an answer**, so none of them stays.',
    done: { title: 'A long task is finished.', text: 'After tasks over 5 minutes, or as you set it. **No sound.**' },
    stopped: { title: 'Something stopped it.', text: '**The line says what it was**: a sign-in, a payment, busy servers.' },
    limit: { title: 'A limit is near.', text: 'At 70% of the 5 hours and at 90% of the week. **You set both.**' },
  },

  setup: {
    title: 'One click connects it.',
    titleQuiet: 'Vortex passes nothing on.',
    /** Where the chats run, and what is between them and Vortex. */
    homes: ['Claude app', 'Terminal', 'VS\u00a0Code'],
    socket: 'a file only your account can open',
    mac: 'Your Mac',
    figure: 'Your Mac: chats in the Claude app, in a terminal and in VS Code reach Vortex at the notch through a file on the Mac. Vortex sends none of it on.',
    /** `docs`: the feature's own, among its source; `privacy`: the landing's section on it. */
    facts: (docs: string, privacy: string) => [
      {
        title: 'Add Agents',
        text: 'Choose Agents during setup, or later in Features. **Vortex connects itself**, and needs no macOS permission for it.',
      },
      {
        title: 'Kept in memory only',
        text: `Vortex keeps what your chats say **in memory, never in a file or a log**, and sends it nowhere. Claude Code itself goes online, as it does without Vortex. [More on privacy](${privacy}).`,
      },
      {
        title: 'Remove it any time',
        text: `Remove Agents in Features, and **its plugin goes with it**. The source is open under GPL\u20113.0, so you can [read what it does](${docs}).`,
      },
    ],
    /** `keys`: the guide on keys that Claude uses without seeing them. */
    note: (issues: string, keys: string) =>
      `Agents is in beta. Is something off? [Tell us on GitHub](${issues}). Vortex can also let Claude [use your keys without seeing them](${keys}). Vortex isn’t made by Anthropic.`,
  },

  /** In the site's own download block, for whoever comes for Agents. */
  download: {
    terminal: 'One line in Terminal installs it',
    byHand: 'Or open the download by hand:',
    needs: 'Agents needs none of these.',
  },
} as const;
