// What Claude Code's page promises, held to the app: its words and its numbers. An app that changes one of them fails here, in
// the very change (.github/workflows/site.yml runs for all that is read here), and the page is mended with it. Only code and
// the app's strings are read: how a doc says a thing is its own affair.
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { describe, expect, it } from 'vitest';
import { en } from '../copy/claude-code-notch/en';
import { cardsOf, example, linesOf } from './agents-page';
import { inlineText } from './inline';

const root = resolve(process.cwd(), '..');
/** What of the app is read here, from the repository's root on. */
const read = new Set<string>();
const app = (path: string) => {
  read.add(`Packages/${path}`);
  return readFileSync(resolve(root, 'Packages', path), 'utf8');
};
const wordsOf = (path: string) => Object.keys((JSON.parse(app(path)) as { strings: Record<string, unknown> }).strings);
const catalogs = new Set([
  ...wordsOf('Features/Agents/Sources/Resources/Localizable.xcstrings'),
  ...wordsOf('Shell/Sources/Resources/Localizable.xcstrings'),
]);

/** Every string of the page, functions called with something that reads. */
function stringsOf(value: unknown): string[] {
  if (typeof value === 'string') return [value];
  if (typeof value === 'function') return stringsOf((value as (...args: unknown[]) => unknown)(...Array.from({ length: value.length }, () => 7)));
  return typeof value === 'object' && value !== null ? Object.values(value).flatMap(stringsOf) : [];
}

/** The page's file among the guides, without its comments, on one line. */
const guide = readFileSync(resolve(process.cwd(), 'src/content/pages/en/claude-code-notch.md'), 'utf8')
  .replace(/^#.*\n/gm, '')
  .replace(/\s+/g, ' ');
const { app: appWords, ...pageWords } = en;
const all = [...stringsOf(en), guide].map(inlineText);
/** The page's sentences, for what may never stand in one. */
const sentences = all.flatMap((text) => text.replace(/\s+/g, ' ').split(/(?<=[.?!;])\s/));

const cards = cardsOf(en);
const lines = linesOf(en);

describe('the cards', () => {
  it('say the app’s own words, letter for letter', () => {
    const { sender, limitUsed, ...rest } = appWords;
    expect(sender).toBe('Claude');
    const keys = [
      ...Object.values(rest).map((word) => (typeof word === 'string' ? word : word('%@'))),
      limitUsed('%lld%'),
    ];
    for (const key of keys) expect(catalogs, key).toContain(key);
  });

  it('warn of the long command as the app does, and only of that', () => {
    const { box } = cards.whole;
    const commands = box.lines.map(({ text }) => text);
    expect(app('Features/Agents/Sources/CommandHint.swift')).toMatch(/words\.contains\("--force"\)/);
    expect(commands.filter((command) => command.split(' ').includes('--force'))).toEqual([commands.at(-1)]);
    expect(box.warning).toBe(appWords.skipsChecks);
    // None of what the app also looks for, or it would say more.
    for (const command of commands) expect(command).not.toMatch(/\brm\b|\bsudo\b|--hard|\bcurl\b|\bwget\b/);
  });

  it('bring out, in the list of chats, the card of the very chat one clicks', () => {
    const { rows } = cards.chats;
    expect(rows.filter((row) => 'opens' in row).map(({ note }) => note.startsWith(appWords.waits))).toEqual([true, true]);
    for (const row of rows) {
      if (!('opens' in row)) continue;
      const card = cards[row.opens as 'layout' | 'push'];
      expect([card.topic, card.place]).toEqual([row.title, row.place]);
    }
  });
});

describe('the numbers', () => {
  const settings = app('Features/Agents/Sources/AgentsSettings.swift');
  /** From how much on the notch speaks up by itself, unless the person sets it. */
  const thresholds = { fiveHours: 70, week: 90 };
  /** For how many seconds each stays, unless one points at it: a card, and a line on a task that is done. */
  const stays = { card: 20, done: 3 };

  it('are the app’s: from how much on the notch speaks up', () => {
    expect(settings).toContain(`fiveHour = Limit(threshold: ${thresholds.fiveHours})`);
    expect(settings).toContain(`week = Limit(threshold: ${thresholds.week})`);
    expect(guide).toContain(`at ${thresholds.fiveHours}% of the 5-hour limit and at ${thresholds.week}% of the weekly one`);
    expect(en.news.limit.text).toContain(`At ${thresholds.fiveHours}% of the 5-hour limit and at ${thresholds.week}% of the weekly one`);
  });

  it('show one limit that the notch speaks of, and one it doesn’t yet', () => {
    expect(example.fiveHours).toBeGreaterThan(thresholds.fiveHours);
    expect(example.week).toBeLessThan(thresholds.week);
    expect(lines.limit.title).toContain(`${example.fiveHours}%`);
  });

  it('are the app’s: how long a card and a line stay', () => {
    const line = /id: Self\.doneLine[^\n]*?staysFor: \.seconds\((\d+)\)/.exec(app('Features/Agents/Sources/ChatCards.swift'))?.[1];
    expect(Number(/length = Duration\.seconds\((\d+)\)/.exec(app('Shell/Sources/Cards/NotchCardsFeature.swift'))?.[1])).toBe(stays.card);
    expect(Number(line)).toBe(stays.done);
    expect(en.later.facts[0].text).toContain(`After ${stays.card} seconds`);
    expect(guide).toContain(`at the notch for ${stays.done} seconds`);
  });

  it('are the app’s: after which tasks it says so', () => {
    const minutes = Number(/finishedTasks = FinishedTasks\.over(\d+)Minutes/.exec(settings)?.[1]);
    expect(en.news.done.text).toContain(`over ${minutes} minutes`);
    expect(guide).toContain(`over ${minutes} minutes`);
    expect(settings).toContain('case any, over1Minute, over5Minutes, over10Minutes, never');
    expect(guide).toContain('any task, 1 or 10 minutes, or never');
  });

  it('are none for macOS’s permissions: the feature declares no need of one', () => {
    expect(app('Features/Agents/Sources/AgentsModule.swift')).not.toContain('permissionNeeds');
    expect(en.setup.facts('', '')[0]?.text).toContain('needs no macOS permission');
    expect(en.download.needs).toBe('Agents needs none of these.');
  });
});

describe('the tests of the page', () => {
  it('run whenever something changes in the app that they read', () => {
    const workflow = readFileSync(resolve(root, '.github/workflows/site.yml'), 'utf8');
    const paths = [...workflow.matchAll(/^    paths:\n((?:      [-#] .*\n)+)/gm)].map(([, list]) =>
      [...(list ?? '').matchAll(/- '([^']+)'/g)].map(([, path]) => path ?? ''),
    );
    expect(paths).toHaveLength(2);
    expect(paths[0]).toEqual(paths[1]);
    const covers = (path: string, file: string) => (path.endsWith('/**') ? file.startsWith(path.slice(0, -2)) : path === file);
    for (const file of read) expect(paths[0]?.some((path) => covers(path, file)), file).toBe(true);
  });
});

describe('the words', () => {
  it('have no em dash, and promise nothing nobody measured', () => {
    for (const text of [...stringsOf(pageWords), guide]) {
      expect(text).not.toContain('—');
      expect(text).not.toMatch(/\bthe only\b|\bthe best\b|\bthe first (?:app|notch|one)\b|hours saved|always allow|auto-approve|\bsecure\b|protects you/i);
    }
  });

  it('say of VS Code that Vortex hears it, never that one can answer there: nobody has tried', () => {
    const named = sentences.filter((sentence) => /VS\sCode/.test(sentence) && /\banswer/i.test(sentence));
    expect(named).toEqual([]);
  });

  it('say of Vortex what it keeps and sends, never of the chats: Claude Code goes online', () => {
    for (const sentence of sentences) expect(sentence).not.toMatch(/nothing leaves|never leaves|stays? (?:on|with) (?:your Mac|you)\b/i);
    expect(sentences).toContain('Claude Code itself goes online, as it does without Vortex.');
  });

  it('give no share of the permissions that can be answered here: nobody has counted', () => {
    for (const sentence of sentences) expect(sentence).not.toMatch(/\bmost of them\b|\bnearly all\b/i);
  });

  it('have one white phrase in every paragraph', () => {
    const { answers, news, later, setup, chats, hero } = en;
    const longer = [hero, chats, ...Object.values(answers), news, news.done, news.stopped, news.limit, ...later.facts, ...setup.facts('', '')].map((part) =>
      'sub' in part ? part.sub : part.text,
    );
    for (const text of longer) expect(text.match(/\*\*[^*]+\*\*/g), text).toHaveLength(1);
  });

  it('name Anthropic once as its maker, who isn’t ours, and otherwise only its docs', () => {
    const named = sentences.filter((sentence) => sentence.includes('Anthropic'));
    expect(named.filter((sentence) => !sentence.includes('Anthropic’s docs'))).toEqual(['Vortex isn’t made by Anthropic.']);
  });
});
