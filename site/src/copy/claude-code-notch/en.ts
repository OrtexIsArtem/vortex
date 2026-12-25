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
    /** Beside the closed notch, the same in every language (LimitCards.swift). */
    markFiveHours: (percent: number | string) => `5h ${percent}%`,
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
    run: { text: 'Run the login tests again' },
    theme: {
      title: 'Which theme comes first?',
      system: { title: 'The Mac’s own', detail: 'Light by day, dark by night' },
      dark: { title: 'Always dark', detail: 'With a switch in the footer' },
    },
    readme: { before: 'Needs Node 18.', after: 'Needs Node 22 or later.', result: 'The README names Node 22 now.' },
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
    { label: 'Answers', href: '#answers' },
    { label: 'Chats', href: '#chats' },
    { label: 'Limits', href: '#limits' },
    { label: 'FAQ', href: '#faq' },
  ],

  hero: {
    sub: 'When a chat stops and waits for your input, **a card comes out of your MacBook’s notch**. Read it, click an answer, and Claude goes on.',
    meta: 'For Claude Code in the Claude app and in a terminal. Part of Vortex, a free, open-source app that lives in the notch. macOS\u00a014 or later, Apple\u00a0silicon.',
    note: 'An example chat',
    works: 'Claude works',
    waits: 'Claude waits for you',
    seconds: (count: number | string) => `${count} sec.`,
    minutes: (count: number | string) => `${count} min.`,
    /** Beside the seconds: what there is to do. After Hide the eyes stand at the notch, and Claude still waits. */
    hints: { ask: 'Click an answer.', hide: 'The card is in the notch. Click the eyes.', open: 'This opens the chat.' },
    /** What Claude does after each answer. */
    after: {
      yes: 'Claude pushes the commits',
      no: 'Claude leaves them for now',
      allow: 'Claude runs the tests',
      deny: 'Claude asks what you want',
      system: 'Claude follows the Mac’s theme',
      dark: 'Claude makes it dark',
      write: 'Claude reads your words',
    },
    pause: 'Pause the example',
    play: 'Play the example',
  },

  hour: {
    title: 'Claude Code waits for your input.',
    titleQuiet: 'You’re in another window.',
    text: 'It works for minutes, then needs a permission or an answer, and **stands still until it has one**. A notification only says so. The card lets you answer. Here is an hour with three chats.',
    /** While the page scrolls through it; without scripts or with Reduce Motion, the other one. */
    textLive: 'Click the answers at the notch, or just scroll.',
    textStill: 'First as it went, then with every answer given at the notch.',
    waits: 'In this example the three chats wait',
    unit: 'minutes in all',
    unitStill: 'minutes in all, answered at the notch',
    start: 'Three chats start. Each will stop to ask.',
    asks: [
      'Claude wants to run a command. All of it stands on the card.',
      'Another chat has a question. Pick an answer.',
      'The first chat is ready to push. Yes, or not yet.',
      'It wants to change a file. You see what changes.',
    ],
    answered: 'Answered. The chat goes on.',
    over: (minutes: number) => `The same work, ${minutes} minutes sooner.`,
    again: 'Play it again',
    minutes: (count: number) => `${count} min`,
    /** Under the hour, for whoever only scrolled past it: its sums, from the same data. */
    result: (before: number, after: number) => `${before} minutes of waiting. Answered at the notch,\u00a0${after}.`,
    resultQuiet: (after: string, before: string) => `The same work is done at ${after}, not at ${before}.`,
    note: 'An example hour, drawn by hand, with half a minute for each answer at the notch. Yours depends on how often it asks and how soon you answer.',
    /** The strip in words, for those who don’t see it. */
    told: {
      works: (minutes: number) => `works ${minutes} minutes`,
      waits: (minutes: number) => `waits ${minutes}`,
      chat: (name: string, parts: string, end: string) => `${name}: ${parts}, done at ${end}.`,
      answered: (minutes: number | string) => `Answered. In this example the three chats now wait ${minutes} minutes in all.`,
    },
  },

  answers: {
    title: 'The whole question is on the card.',
    titleQuiet: 'The answer goes to the chat.',
    text: 'The chat’s name and folder stand at the top. **Nothing is ever answered without your click or your Return.**',
    read: {
      title: 'Read all of it. Then allow.',
      text: 'A permission shows the whole command, or every line of a change, word for word. **Allow stays grey until you have seen the last line**, and counts for this one call.',
      /** For a pointer, and for a finger. */
      tryIt: 'Scroll this one to its end.',
      tryTouch: 'Tap this one and scroll to its end.',
      hint: 'The card warns of `rm`, `sudo`, `--force`, `reset --hard` and of a download that runs at once. A hint, not a guard.',
    },
    pick: {
      title: 'Pick an answer, or say it yourself.',
      text: 'Claude’s options, and what each one means. Some questions take several. **Other… takes your own words**, letter for letter, and the eyes read along. Up to four questions at once, a card each.',
    },
  },

  later: {
    title: 'Not now?',
    titleRest: 'It waits.',
    back: 'Bring the card back',
    /** Once nothing waits in the notch any more: a second Hide, or an answer. */
    hidden: 'Only the chat has the question now.',
    answered: 'Answered. The chat goes on.',
    again: 'Play it again',
    facts: [
      {
        title: 'It folds by itself.',
        text: 'After 20 seconds, or at once when you press Hide. Two eyes stay in the notch, and **a click on them brings the card back**. Hide it again, and only the chat still has the question.',
        tryIt: 'Try it.',
      },
      {
        title: 'It holds back while you type.',
        text: 'The card comes out in a pause, and **your keyboard stays where it is**. Only Other… takes it, while you write.',
      },
      {
        title: 'It comes when you’re there.',
        text: 'Away from the Mac, **the card waits until you’re back**. The chat you wrote to last stays quiet while its app is in front; the app’s other chats still bring their cards.',
      },
    ],
  },

  chats: {
    title: 'Which chat is waiting?',
    titleQuiet: 'One card lists your open chats.',
    text: '**The ones that wait for you stand first**, then the ones at work, then the rest. A button in Vortex or your own shortcut opens the list. Click a chat that waits, and its card comes out. Click any other, and its app comes forward.',
  },

  news: {
    title: 'Done, stopped, near a limit.',
    titleQuiet: 'One line passes and is gone.',
    text: 'None of these needs an answer. A line comes out under the notch and goes by itself.',
    done: {
      title: 'A long task is finished.',
      text: 'The line passes for 3 seconds, **without a sound**, after tasks over 5 minutes. Change that to any task, 1 or 10 minutes, or never.',
    },
    stopped: {
      title: 'Something stopped it.',
      text: 'An error stays for 10 seconds and says what it is. Missed it? **The eyes in the notch look worried** until that chat goes on.',
    },
  },

  limits: {
    title: 'At the bottom of every card: your limits, and how full the chat is.',
    /** At a tick on the bar: where the notch says so by itself. */
    tick: (percent: number) => `${percent}%`,
    ticks: '**The notch tells you at the tick**, once, for 6 seconds. Then a small mark stands beside it while Claude works. You can move both ticks, from 50% to 95%.',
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
      { name: 'The Claude app', text: 'Notifications for questions, permissions and finished tasks. For a permission they have an Allow once button.' },
    ],
    ours: { name: 'With Vortex', text: 'The question itself, with the buttons that answer it.' },
    note: 'What each does by itself, as of December 2026.',
  },

  stays: {
    title: 'Some answers stay in the chat.',
    titleQuiet: 'The card takes you there.',
    cases: [
      { name: 'A plan', text: 'Reject it at the notch. To approve it, open the chat. In plan and auto mode some permissions wait there too.' },
      { name: 'Too much for a card', text: 'Over 200 lines, say. Deny it at the notch, or open the chat.' },
      { name: 'Forms and sign-ins', text: 'The card says what waits, and opens the chat.' },
      {
        name: 'In a terminal',
        text: 'A question has a line for your own words. Ready answers like those on the first card come from the Claude app. The card brings the terminal forward; you find the tab.',
      },
      { name: 'VS\u00a0Code', text: 'The card comes, from Claude Code 2.1.287 on. Answering from it isn’t tried yet.' },
      { name: '`claude -p`, scripts, `claude --bg`', text: 'No cards for these: nobody is there to answer.' },
    ],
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
        text: 'Choose Agents during setup, or later in Features. **Vortex connects itself**, and needs no macOS permission for it. Chats that were open before may join only after Claude restarts.',
      },
      {
        title: 'Kept in memory only',
        text: `Vortex keeps what your chats say **in memory, never in a file or a log**, and sends it nowhere. Claude Code itself goes online, as it does without Vortex. No account, no analytics. [More on privacy](${privacy}).`,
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
