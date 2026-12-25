// The first screen of Claude Code's page (components/agents/Hero.astro): the chat works, stops to ask, its card comes out of the
// page's own notch, and an answer sets it going again. If the visitor only looks, a drawn pointer answers for him. The pause
// stops all of it, and it stands still while nobody sees it.
import { calm, onSight, reduced, Steps } from './calm';
import { LiveCard } from './card';
import { LiveEyes } from './eyes';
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
const [status, says, counts, hints] = [part('status'), part('says'), part('counts'), part('hint')];
const works = part('works').dataset.works;
const after = JSON.parse(status.dataset.after ?? '{}') as Record<string, string>;
const hintOf = JSON.parse(status.dataset.hints ?? '{}') as Record<string, string>;
/** What the chat asks, one after another. */
const turns = [...card.root.querySelectorAll<HTMLElement>('[data-page]')].map(({ dataset }) => dataset.page ?? '');
/** The closed notch with the one who waits in its ear, once the card was put away. */
const mark = part('mark');
const back = part('eyes-back');
const eyes = new LiveEyes(back.querySelector<SVGSVGElement>('[data-eyes]')!, { isOut: false });

/** What comes next, and the seconds that Claude has waited. */
const [steps, seconds] = [new Steps(), new Steps()];
let turn = 0;
/** Grows as a card comes and as it goes: what was on its way for an older one stops there. */
let round = 0;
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

/** For how long it has waited, in minutes from one on. */
function waitedFor(): string {
  const [form, count] = waited < 60 ? [status.dataset.seconds, waited] : [status.dataset.minutes, Math.floor(waited / 60)];
  return (form ?? '').replace('%', String(count));
}

/** What Claude does and, while it waits, for how long already, and what there is to do. */
function tell(words: string | undefined, hint = ''): void {
  says.textContent = words ?? '';
  counts.textContent = isWaiting && !reduced.matches ? waitedFor() : '';
  hints.textContent = hintOf[hint] ?? '';
  status.dataset.now = hint;
}

/** The next question, or once more the one that was put away: Claude has waited for that one all the while. */
function ask(): void {
  round += 1;
  if (!isWaiting) {
    isWaiting = true;
    waited = 0;
    tape.waits();
    seconds.then(1000, count);
  }
  if (eyes.isOut) eyes.play('sink');
  mark.classList.remove('is-on');
  card.show(turns[turn]);
  tell(status.dataset.waits, 'ask');
  steps.then(4600, answerForHim);
}

function count(): void {
  waited += 1;
  counts.textContent = waitedFor();
  seconds.then(1000, count);
}

/** The drawn pointer goes to the first answer and clicks it, unless the visitor is at the card himself. */
async function answerForHim(): Promise<void> {
  const target = card.root.querySelector<HTMLElement>('[data-page].is-in :is([data-kind="main"], .nc__option)');
  const mine = round;
  const mayNot = () => !card.isOut || isHis || isStill() || !isSeen;
  const again = () => {
    pointer.leave();
    if (card.isOut) steps.then(1600, answerForHim);
  };
  if (!target || mayNot()) return again();
  await pointer.goTo(target);
  // Answered meanwhile by the visitor himself: what comes next is on its way already.
  if (mine !== round) return;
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
  const mine = (round += 1);
  window.setTimeout(() => pointer.leave(), 500);
  if (id === 'hide' || id === 'open') {
    // Nobody has answered: the line stays bare, and the seconds go on.
    tell(status.dataset.waits, id);
    steps.stop();
    if (id === 'open') return steps.then(isStill() ? 1400 : 3400, ask);
    window.setTimeout(() => mine === round && stand(), reduced.matches ? 0 : 280);
    return;
  }
  isWaiting = false;
  seconds.stop();
  tape.works();
  tell(after[id] ?? works);
  turn = (turn + 1) % turns.length;
  steps.then(isStill() ? 1400 : 1300, ask);
};

/** Put away, the card is in the notch, with the one who waits: a click on it brings the card back, or after a while it comes by
 * itself, for whoever has gone on reading. */
function stand(): void {
  mark.classList.add('is-on');
  eyes.play('climb', { delay: 0.16 });
  if (!isStill()) steps.then(7000, ask);
}

back.addEventListener('click', () => {
  if (card.isOut) return;
  const isByKey = document.activeElement === back;
  ask();
  if (isByKey) card.root.querySelector<HTMLElement>('[data-page].is-in [data-answer="hide"]')?.focus({ preventScroll: true });
});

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
  // Between two questions there is nothing to look at: the next one comes at once, and stays.
  if (calm.isPaused && !card.isOut && !mark.classList.contains('is-on')) ask();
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
if (reduced.matches) {
  isWaiting = true;
  tell(status.dataset.waits, 'ask');
} else {
  // The chat works for a moment, and then its first question comes.
  tell(works);
  card.home();
  hero.classList.remove('is-coming');
  steps.then(tape.lead, ask);
}
run();
