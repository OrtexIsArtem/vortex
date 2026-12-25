// What Claude Code's page promises, held to the app: its words and its numbers. An app that changes one of them fails here, in
// the very change (.github/workflows/site.yml runs for all that is read here), and the page is mended with it. Only code and
// the app's strings are read: how a doc says a thing is its own affair.
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { describe, expect, it } from 'vitest';
import { en } from '../copy/claude-code-notch/en';
import { cardsOf, example, hourCards, linesOf, stays, thresholds } from './agents-page';
import { inlineText } from './inline';
import { asks, quick } from './waiting-hour';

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

/** The page's file among the guides, without its comments. */
const guide = readFileSync(resolve(process.cwd(), 'src/content/pages/en/claude-code-notch.md'), 'utf8').replace(/^#.*\n/gm, '');
const { app: appWords, ...pageWords } = en;
const all = [...stringsOf(en), guide].map(inlineText);
/** The page's sentences, for what may never stand in one. */
const sentences = all.flatMap((text) => text.replace(/\s+/g, ' ').split(/(?<=[.?!;])\s/));

const cards = cardsOf(en);
const lines = linesOf(en);

describe('the cards', () => {
  it('say the app’s own words, letter for letter', () => {
    const { sender, limitUsed, markFiveHours, ...rest } = appWords;
    expect(sender).toBe('Claude');
    expect(app('Features/Agents/Sources/LimitCards.swift')).toContain(`"${markFiveHours('\\(percent)')}"`);
    const keys = [
      ...Object.values(rest).map((word) => (typeof word === 'string' ? word : word('%@'))),
      limitUsed('%lld%'),
    ];
    for (const key of keys) expect(catalogs, key).toContain(key);
  });

  it('answer to the hour’s questions, each in the chat that asks', () => {
    const names = [en.cards.login.topic, en.cards.dark.topic, en.cards.docs.topic];
    expect(hourCards.map((card) => cards[card].topic)).toEqual(asks.map(({ chat }) => names[chat]));
    expect(en.hour.asks).toHaveLength(asks.length);
  });

  it('take the first screen’s answers to words on what Claude does then, or on what the visitor can do', () => {
    for (const name of ['push', 'run', 'theme'] as const) {
      const card = cards[name];
      const answers = [...card.buttons, ...('rows' in card ? card.rows : [])].map(({ id }) => id);
      for (const id of answers) expect(Object.keys({ ...en.hero.after, ...en.hero.hints }), `${name}: ${id}`).toContain(id);
    }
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

  it('name what the app looks for in a command, all of it and nothing else', () => {
    const hint = app('Features/Agents/Sources/CommandHint.swift');
    for (const word of ['"rm"', '"sudo"', '"--force"', '"reset"', '"--hard"', '"curl"']) expect(hint, word).toContain(word);
    expect(hint.match(/^  case ([\w, ]+)$/m)?.[1]?.split(', ')).toHaveLength(5);
    for (const word of ['`rm`', '`sudo`', '`--force`', '`reset --hard`', 'download']) expect(en.answers.read.hint).toContain(word);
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

  it('give the last chat of the hour the time it took from its own start', () => {
    expect(lines.last.title).toBe('Done in 29 min · Update the docs');
  });
});

describe('the numbers', () => {
  const settings = app('Features/Agents/Sources/AgentsSettings.swift');

  it('are the app’s: from how much on the notch speaks up, and where that can be set', () => {
    expect(settings).toContain(`fiveHour = Limit(threshold: ${thresholds.fiveHours})`);
    expect(settings).toContain(`week = Limit(threshold: ${thresholds.week})`);
    expect(guide).toMatch(new RegExp(`${thresholds.fiveHours}% of the 5 hours or ${thresholds.week}% of the week`));
    expect(app('Features/Agents/Sources/Limit.swift')).toContain('stride(from: 50, through: 95, by: 5)');
    expect(en.limits.ticks).toContain('from 50% to 95%');
  });

  it('show one limit past its tick, as the notch says then, and one before', () => {
    expect(example.fiveHours).toBeGreaterThan(thresholds.fiveHours);
    expect(example.week).toBeLessThan(thresholds.week);
    expect(lines.limit.title).toContain(`${example.fiveHours}%`);
  });

  it('are the app’s: how long a card and a line stay', () => {
    const cardsCode = app('Features/Agents/Sources/ChatCards.swift');
    const limitsCode = app('Features/Agents/Sources/LimitCards.swift');
    const line = (code: string, id: string) => Number(new RegExp(`id: ${id}[^\\n]*?staysFor: \\.seconds\\((\\d+)\\)`).exec(code)?.[1]);
    expect(Number(/length = Duration\.seconds\((\d+)\)/.exec(app('Shell/Sources/Cards/NotchCardsFeature.swift'))?.[1])).toBe(stays.card);
    expect(line(cardsCode, 'Self\\.doneLine')).toBe(stays.done);
    expect(line(cardsCode, 'failed\\.card')).toBe(stays.stopped);
    expect(line(limitsCode, 'Self\\.limitLine')).toBe(stays.limit);
    expect(en.later.facts[0].text).toContain(`After ${stays.card} seconds`);
    expect(en.news.done.text).toContain(`for ${stays.done} seconds`);
    expect(en.news.stopped.text).toContain(`for ${stays.stopped} seconds`);
    expect(en.limits.ticks).toContain(`for ${stays.limit} seconds`);
    expect(guide).toContain(`at the notch for ${stays.done} seconds`);
  });

  it('are the app’s: after which tasks it says so, and when a number is old', () => {
    const minutes = Number(/finishedTasks = FinishedTasks\.over(\d+)Minutes/.exec(settings)?.[1]);
    expect(en.news.done.text).toContain(`over ${minutes} minutes`);
    expect(guide).toContain(`over ${minutes} minutes`);
    expect(settings).toContain('case any, over1Minute, over5Minutes, over10Minutes, never');
    for (const text of [en.news.done.text, guide]) expect(text).toContain('any task, 1 or 10 minutes, or never');
    const old = Number(/oldAge: TimeInterval = (\d+) \* 60/.exec(app('Features/Agents/Sources/LimitCards.swift'))?.[1]);
    expect(en.limits.note).toContain(`over ${old} minutes old`);
  });

  it('are the app’s: what a card can show whole, and how many questions come together', () => {
    const lines = Number(/lines\.count <= (\d+)/.exec(app('Core/Sources/WordForWord.swift'))?.[1]);
    expect(en.stays.cases.find(({ name }) => name === 'Too much for a card')?.text).toContain(`Over ${lines} lines`);
    expect(app('Features/Agents/Sources/Bridge/Ask.swift')).toContain('(1...4).contains(questions.count)');
    expect(en.answers.pick.text).toContain('Up to four questions at once');
  });

  it('are none for macOS’s permissions: the feature declares no need of one', () => {
    expect(app('Features/Agents/Sources/AgentsModule.swift')).not.toContain('permissionNeeds');
    expect(en.setup.facts('', '')[0]?.text).toContain('needs no macOS permission');
    expect(en.download.needs).toBe('Agents needs none of these.');
  });

  it('are the hour’s own: half a minute for an answer', () => {
    expect(quick).toBe(0.5);
    expect(en.hour.note).toContain('half a minute for each answer');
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

  it('have one white phrase in every longer paragraph', () => {
    const longer: string[] = [
      ...[en.hero.sub, en.hour.text, en.answers.text, en.answers.read.text, en.answers.pick.text],
      ...[en.chats.text, en.news.done.text, en.news.stopped.text, en.limits.ticks],
      ...[...en.later.facts, ...en.setup.facts('', '')].map(({ text }) => text),
    ];
    for (const text of longer) expect(text.match(/\*\*[^*]+\*\*/g), text).toHaveLength(1);
  });

  it('name Anthropic once as its maker, who isn’t ours, and otherwise only its docs', () => {
    const named = sentences.filter((sentence) => sentence.includes('Anthropic'));
    expect(named.filter((sentence) => !sentence.includes('Anthropic’s docs'))).toEqual(['Vortex isn’t made by Anthropic.']);
  });
});
