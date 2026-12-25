// The first screen of Claude Code's page (components/agents/Hero.astro): the chat works, stops to ask, its card comes out of the
// page's own notch, and an answer sets it going again. If the visitor only looks, a drawn pointer answers for him. The pause
// stops all of it, and it stands still while nobody sees it.
import { calm, onSight, reduced, Steps } from './calm';
import { LiveCard } from './card';
import { DrawnPointer } from './pointer';
import { Tape } from './tape';

const hero = document.querySelector<HTMLElement>('[data-hero]');
if (!hero) throw new Error('The first screen is missing from the page');

function part<T extends HTMLElement = HTMLElement>(name: string): T {
  const element = hero!.querySelector<T>(`[data-${name}]`);
  if (!element) throw new Error(`The first screen has no ${name}`);
  return element;
}

const card = new LiveCard(part('nc'));
const pointer = new DrawnPointer(part('pointer'));
const tape = new Tape(part('tape'));
const [status, says, counts] = [part('status'), part('says'), part('counts')];
const after = JSON.parse(status.dataset.after ?? '{}') as Record<string, string>;
/** What the chat asks, one after another. */
const turns = [...card.root.querySelectorAll<HTMLElement>('[data-page]')].map(({ dataset }) => dataset.page ?? '');

/** What comes next, and the seconds that Claude has waited. */
const [steps, seconds] = [new Steps(), new Steps()];
let turn = 0;
let isWaiting = false;
let waited = 0;
let isSeen = true;
/** The visitor's own pointer or keyboard is on the card: the drawn one keeps away. */
let isHis = false;

/** Nothing moves by itself, but the cards still answer. */
const isStill = () => reduced.matches || calm.isPaused;

/** The steps, the seconds and the strip go on together, or stand still together. */
function run(): void {
  const is = isSeen && !document.hidden;
  steps.run(is);
  seconds.run(is && !isStill());
  tape.run(is && !isStill());
}

function tell(words: string | undefined): void {
  says.textContent = words ?? '';
  counts.textContent = isWaiting && waited > 0 ? (status.dataset.seconds ?? '').replace('%', String(waited)) : '';
}

function ask(): void {
  isWaiting = true;
  waited = 0;
  tape.waits();
  card.show(turns[turn]);
  tell(status.dataset.waits);
  seconds.then(1000, count);
  steps.then(2100, answerForHim);
}

function count(): void {
  waited += 1;
  tell(status.dataset.waits);
  seconds.then(1000, count);
}

/** The drawn pointer goes to the first answer and clicks it, unless the visitor is at the card himself. */
async function answerForHim(): Promise<void> {
  const target = card.root.querySelector<HTMLElement>('[data-page].is-in :is([data-kind="main"], .nc__option)');
  const mayNot = () => !card.isOut || isHis || isStill() || !isSeen;
  const again = () => {
    pointer.leave();
    if (card.isOut) steps.then(1600, answerForHim);
  };
  if (!target || mayNot()) return again();
  await pointer.goTo(target);
  steps.then(360, () => {
    if (mayNot()) return again();
    pointer.press(true);
    steps.then(110, () => {
      pointer.press(false);
      if (mayNot()) again();
      else card.answer(target.dataset.answer ?? '');
    });
  });
}

card.onAnswer = ({ id }) => {
  isWaiting = false;
  seconds.stop();
  window.setTimeout(() => pointer.leave(), 500);
  tape.works();
  tell(after[id] ?? status.dataset.works);
  // The one put away comes back; an answered one is followed by the next.
  if (id !== 'hide' && id !== 'open') turn = (turn + 1) % turns.length;
  steps.then(isStill() ? 1400 : 3400, ask);
};

for (const [type, is] of [
  ['pointerenter', true],
  ['pointerleave', false],
  ['focusin', true],
  ['focusout', false],
] as const) {
  card.root.addEventListener(type, (event) => {
    if (event instanceof PointerEvent && event.pointerType !== 'mouse') return;
    isHis = is;
    if (is) pointer.leave();
  });
}

// MARK: Pause

const pause = part('pause');
const labels = [pause.getAttribute('aria-label') ?? '', pause.dataset.playLabel ?? ''] as const;
pause.addEventListener('click', () => {
  calm.isPaused = !calm.isPaused;
  pause.classList.toggle('is-paused', calm.isPaused);
  pause.setAttribute('aria-label', labels[calm.isPaused ? 1 : 0]);
  if (calm.isPaused) pointer.leave();
  run();
});
const offer = () => (pause.hidden = reduced.matches);
offer();
reduced.addEventListener('change', () => {
  offer();
  run();
});

// MARK: It begins

onSight(hero, (is) => {
  isSeen = is;
  run();
});
document.addEventListener('visibilitychange', run);

// With Reduce Motion it stands at the first question, as it was built.
if (!reduced.matches) {
  // The chat works for a moment, and then its first question comes.
  tell(status.dataset.works);
  card.home();
  hero.classList.remove('is-coming');
  steps.then(tape.lead, ask);
}
run();
