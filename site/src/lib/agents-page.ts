// What Claude Code's page shows of the app: its example cards, from the page's words (copy/claude-code-notch), and the limits'
// example numbers. Pure, so the tests can hold them to the app.
import type { AgentsCopy } from '../copy/claude-code-notch';
import type { CardButton, CardMeter, NotchCard, NotchLine } from './notch-card';

/** From how much on the notch speaks up by itself, unless the person sets it (AgentsSettings.swift). */
export const thresholds = { fiveHours: 70, week: 90 } as const;

/** For how many seconds each stays, unless one points at it: a card, and a line on a task that is done (NotchCardsFeature.swift,
 * ChatCards.swift). */
export const stays = { card: 20, done: 3 } as const;

/** The account of the page's examples, in percent: past the first threshold, not past the second. */
export const example = { fiveHours: 72, week: 61, context: 48 } as const;

/** A command that takes a line of its own for each step: eleven, where a card has room for eight. The last one is why it is
 * worth reading to the end. */
const longCommand = [
  'cd ~/weather-app',
  'npm ci',
  'npm run lint',
  'npm test -- login --reporter=dot',
  'npm run build',
  'node scripts/check-size.mjs --max 180',
  'git add -A',
  'git commit -m "Wait for the session before the redirect"',
  'git fetch origin main',
  'git rebase origin/main',
  'git push --force',
];

/** What Claude has drawn of each layout. */
const samples = {
  list: 'Mon   sun     21\nTue   cloud   17\nWed   rain    14\nThu   sun     19',
  columns: '+-------+-------+-------+-------+\n|  Mon  |  Tue  |  Wed  |  Thu  |\n|   21  |   17  |   14  |   19  |\n+-------+-------+-------+-------+',
  curve: "21  *.                 .*\n17     `*.          .-'\n14        `-.__*__.-'\n    Mon    Tue    Wed    Thu",
};

export function cardsOf({ app, cards }: AgentsCopy) {
  const open: CardButton = { id: 'open', kind: 'open', title: app.openChat };
  const other: CardButton = { id: 'write', kind: 'write', title: app.other };
  const permission: CardButton[] = [open, { id: 'deny', kind: 'other', title: app.deny }, { id: 'allow', kind: 'main', title: app.allow }];
  const limits = (fiveHours: number, week: number, context: number): CardMeter[] => [
    { title: app.fiveHours, value: fiveHours / 100 },
    { title: app.week, value: week / 100 },
    { title: app.context, value: context / 100 },
  ];

  return {
    push: {
      ...cards.login,
      title: cards.push.title,
      text: cards.push.text,
      buttons: [open, other, { id: 'no', kind: 'other', title: cards.push.no }, { id: 'yes', kind: 'main', title: cards.push.yes }],
      meters: limits(34, 61, 48),
    },
    edit: {
      ...cards.docs,
      title: app.edit('README.md'),
      box: {
        lines: [
          { text: '/Users/me/server/README.md' },
          { kind: 'removed', text: cards.readme.before },
          { kind: 'added', text: cards.readme.after },
        ],
      },
      buttons: permission,
      meters: limits(36, 61, 57),
    },
    whole: {
      ...cards.login,
      title: app.runCommand,
      text: cards.whole.text,
      box: { rows: 8, lines: longCommand.map((text) => ({ text })), warning: app.skipsChecks },
      buttons: permission,
      meters: limits(38, 62, 51),
    },
    layout: {
      topic: cards.layout.topic,
      place: cards.layout.place,
      title: cards.layout.title,
      rows: [
        { id: 'list', ...cards.layout.list, sample: samples.list },
        { id: 'columns', ...cards.layout.columns, sample: samples.columns },
        { id: 'curve', ...cards.layout.curve, sample: samples.curve },
      ],
      buttons: [open, other],
      meters: limits(35, 61, 40),
    },
    checks: {
      topic: cards.checks.topic,
      place: cards.checks.place,
      title: cards.checks.title,
      takesSeveral: true,
      rows: [
        { id: 'types', ...cards.checks.types, isOn: true },
        { id: 'tests', ...cards.checks.tests, isOn: true },
        { id: 'size', ...cards.checks.size },
      ],
      buttons: [open, other, { id: 'answer', kind: 'main', title: app.answer }],
      meters: limits(33, 60, 19),
    },
    /** Who waits stands first, the latest above; then who works, then the rest. A click on one that waits brings its card. */
    chats: {
      title: app.chats,
      rows: [
        { id: 'week', title: cards.layout.topic, place: cards.layout.place, note: app.waits, opens: 'layout' },
        { id: 'login', title: cards.login.topic, place: cards.login.place, note: app.waitsFor(cards.minutes(3)), opens: 'push' },
        { id: 'dark', title: cards.dark.topic, place: cards.dark.place, note: app.worksFor(cards.minutes(12)) },
        { id: 'docs', title: cards.docs.topic, place: cards.docs.place, note: app.doneAt('2:05 PM') },
        { id: 'search', title: cards.search.topic, place: cards.search.place, note: app.stoppedAt('1:52 PM') },
      ],
      meters: [
        { title: app.fiveHours, value: example.fiveHours / 100, note: app.resetsAt('4:27 PM') },
        { title: app.week, value: example.week / 100, note: app.resetsOn('December 28 at 10:00 AM') },
      ],
    },
  } satisfies Record<string, NotchCard>;
}

export function linesOf({ app, cards }: AgentsCopy) {
  return {
    done: { title: `${app.doneIn(cards.minutes(12))} · ${cards.login.topic}`, text: cards.done },
    stopped: { title: app.signInAgain, text: cards.docs.topic },
    limit: { title: app.limitUsed(example.fiveHours), text: app.resetsAt('4:27 PM') },
  } satisfies Record<string, NotchLine>;
}
