// What Claude Code's page promises, held to the app: its words, its numbers and its limits. An app that changes one of them
// fails here, and the page is mended with it.
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { describe, expect, it } from 'vitest';
import { en } from '../copy/claude-code-notch/en';
import { cardsOf, example, hourCards, linesOf, thresholds } from './agents-page';
import { inOrder } from './notch-card';
import { asks } from './waiting-hour';

const app = (path: string) => readFileSync(resolve(process.cwd(), '../Packages', path), 'utf8');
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
const all = [...stringsOf(en), guide];
/** The page's sentences, for what may never stand in one. */
const sentences = all.flatMap((text) => text.replace(/\s+/g, ' ').split(/(?<=[.?!;])\s/));

const cards = cardsOf(en);
const lines = linesOf(en);

describe('the cards', () => {
  it('say the app’s own words, letter for letter', () => {
    const { sender, hints, limitUsed, markFiveHours, ...rest } = appWords;
    expect(sender).toBe('Claude');
    expect(app('Features/Agents/Sources/LimitCards.swift')).toContain(`"${markFiveHours('\\(percent)')}"`);
    const keys = [
      ...Object.values(rest).map((word) => (typeof word === 'string' ? word : word('%@'))),
      ...Object.values(hints),
      limitUsed('%lld%'),
    ];
    for (const key of keys) expect(catalogs, key).toContain(key);
  });

  it('answer to the hour’s questions, each in the chat that asks', () => {
    const names = [en.cards.login.topic, en.cards.dark.topic, en.cards.docs.topic];
    expect(hourCards.map((card) => cards[card].topic)).toEqual(asks.map(({ chat }) => names[chat]));
    expect(en.hour.asks).toHaveLength(asks.length);
  });

  it('take the first screen’s answers to words on what Claude does then', () => {
    for (const name of ['push', 'run', 'theme'] as const) {
      const card = cards[name];
      const answers = [...card.buttons, ...('rows' in card ? card.rows : [])].map(({ id }) => id);
      for (const id of answers) expect(Object.keys(en.hero.after), `${name}: ${id}`).toContain(id);
    }
  });

  it('never offer to approve what only the chat can: a plan, a form, too much to show', () => {
    for (const name of ['plan', 'long', 'signIn'] as const) {
      expect(inOrder(cards[name]).main?.kind, name).toBe('open');
      expect(cards[name].buttons.map(({ title }) => title), name).not.toContain(appWords.allow);
    }
  });

  it('give the last chat of the hour the time it took from its own start', () => {
    expect(lines.last.title).toBe('Done in 29 min · Update the docs');
  });
});

describe('the numbers', () => {
  const settings = app('Features/Agents/Sources/AgentsSettings.swift');
  const behavior = app('Features/Agents/docs/behavior.md');

  it('are the app’s: from how much on the notch speaks up, and where that can be set', () => {
    expect(settings).toContain(`fiveHour = Limit(threshold: ${thresholds.fiveHours})`);
    expect(settings).toContain(`week = Limit(threshold: ${thresholds.week})`);
    expect(guide).toMatch(new RegExp(`${thresholds.fiveHours}% of the 5 hours or ${thresholds.week}% of the week`));
    expect(app('Features/Agents/Sources/Limit.swift')).toContain('stride(from: 50, through: 95, by: 5)');
    expect(en.limits.ticks).toContain('from 50% to 95%');
  });

  it('show one limit past its tick, as the line beside it says, and one before', () => {
    expect(example.fiveHours).toBeGreaterThan(thresholds.fiveHours);
    expect(example.week).toBeLessThan(thresholds.week);
    expect(lines.limit.title).toContain(`${example.fiveHours}%`);
  });

  it('are the app’s: how long a card, a line and a number stay as they are', () => {
    expect(app('Shell/Sources/Cards/NotchCardsFeature.swift')).toContain('length = Duration.seconds(20)');
    expect(en.later.facts[0].text).toContain('After 20 seconds');
    expect(behavior).toMatch(/passes for 3 s /);
    expect(en.news.done.text).toContain('for 3 seconds');
    expect(settings).toContain('finishedTasks = FinishedTasks.over5Minutes');
    expect(en.news.done.text).toContain('over 5 minutes');
    expect(behavior).toMatch(/An error passes for 10 s/);
    expect(en.news.stopped.text).toContain('for 10 seconds');
    expect(behavior).toMatch(/reaches its threshold \(settings\.md\) a line says so for 6 s/);
    expect(en.news.limit.text).toContain('for 6 seconds');
    expect(behavior).toMatch(/From 10 minutes on the card says "as of/);
    expect(en.limits.note).toContain('over 10 minutes old');
  });

  it('are the app’s: what a card can show whole, how many questions come together, and which Claude Code it takes', () => {
    expect(app('Core/Sources/WordForWord.swift')).toContain('lines.count <= 200');
    expect(en.stays.long.text).toContain('Over 200 lines');
    expect(app('Features/Agents/docs/waits.md')).toContain('up to four asked together');
    expect(en.answers.pick.text).toContain('Up to four questions at once');
    expect(app('Features/Agents/docs/contracts.md')).toContain('from 2.1.287 on');
    expect(guide).toContain('Claude Code 2.1.287 or later');
  });

  it('are none for macOS’s permissions: the feature declares no need of one', () => {
    expect(app('Features/Agents/Sources/AgentsModule.swift')).not.toContain('permissionNeeds');
    expect(en.setup.facts('', '')[0]?.text).toContain('needs no macOS permission');
  });
});

describe('the rules', () => {
  it('say no more than the app does of when a card stays in, and of what Claude hears after Deny', () => {
    expect(app('Shell/docs/cards.md')).toMatch(/Its app \(`app`\) is in front \| after 30 s, .* doesn't come out by itself any more/);
    expect(en.later.facts[2].text).toContain('While the chat’s app is in front, it doesn’t come out by itself.');
    expect(app('Features/Agents/docs/waits.md')).toContain('Deny tells Claude that the person refused, not to try another way, and to ask what he wants.');
    expect(en.gets.deny).toBe('Denied. Claude is told not to try another way, and to ask what you want.');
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

  it('name Anthropic once as its maker, who isn’t ours, and otherwise only its docs', () => {
    const named = sentences.filter((sentence) => sentence.includes('Anthropic'));
    expect(named.filter((sentence) => !sentence.includes('Anthropic’s docs'))).toEqual(['Vortex isn’t made by Anthropic.']);
  });
});
