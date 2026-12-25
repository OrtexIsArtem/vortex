// The hour on Claude Code's page (components/agents/Hour.astro, lib/waiting-hour.ts). While it is pinned, the scroll holds its
// state: a click on a card, the wheel, a finger on the strip and the keys all lead to the same place of the page, so nothing
// can go out of step. Whoever only scrolls through sees each gap close and the number fall; whoever stops and clicks gets the
// next card by itself, as at the notch.
import { hourCards } from '../../lib/agents-page';
import { asks, askTimes, canRide, clock, hourAt, momentAt, momentOf, quick, ride, wayTo, type HourMoment } from '../../lib/waiting-hour';
import { calm, reduced } from './calm';
import { LiveCard } from './card';
import { LiveEyes } from './eyes';

const root = document.querySelector<HTMLElement>('[data-hour]');
if (!root) throw new Error('The hour is missing from the page');

function part<T extends HTMLElement = HTMLElement>(name: string): T {
  const element = root!.querySelector<T>(`[data-${name}]`);
  if (!element) throw new Error(`The hour has no ${name}`);
  return element;
}

const [track, stage, strip, read, label, unit] = [part('track'), part('stage'), part('strip'), part('read'), part('label'), part('unit')];
const lanes = strip.querySelector<HTMLElement>('[data-lanes]')!;
const [number, time, what, markTime, again, live] = [part('number'), part('time'), part('what'), part('mark-time'), part('again'), part('live')];
const marks = [...part('scale').children];
const saysOf = JSON.parse(what.dataset.asks ?? '[]') as string[];
const card = new LiveCard(part('nc'));

const chats = [...lanes.querySelectorAll<HTMLElement>('[data-lane]')].map((lane) => ({
  lane,
  parts: [...lane.querySelectorAll<HTMLElement>('[data-part]')].map((element) => {
    const drawn = element.querySelector<SVGSVGElement>('[data-eyes]');
    return { element, ask: Number(element.dataset.ask ?? -1), eyes: drawn && new LiveEyes(drawn) };
  }),
  done: lane.querySelector<HTMLElement>('[data-done]')!,
  end: lane.querySelector<HTMLElement>('[data-end]')!,
}));

const [asItWent, answered] = [hourAt(0), hourAt(asks.length)];

// MARK: What it shows

/** Closed −1: nothing yet. */
let shown: HourMoment = { closed: -1, out: null };
/** The number on the page, and the one it is on its way to. */
let count = asItWent.waits;
let target = count;
let counting = 0;
let finale = 0;

/** The number falls, or climbs back, for as long as a gap takes to close. */
function countTo(minutes: number): void {
  if (minutes === target) return;
  target = minutes;
  cancelAnimationFrame(counting);
  const [from, start] = [count, performance.now()];
  const step = (now: number) => {
    const t = Math.min(1, Math.max(0, (now - start) / 620));
    count = from + (target - from) * (1 - (1 - t) ** 3);
    number.textContent = String(Math.round(count));
    if (t < 1) counting = requestAnimationFrame(step);
  };
  counting = requestAnimationFrame(step);
}

/** `isGiven`: the card has just gone home with the visitor's own answer. */
function show({ closed, out }: HourMoment, isGiven = false): void {
  if (closed === shown.closed && out === shown.out) return;
  const before = shown;
  shown = { closed, out };
  const hour = hourAt(closed);
  const isOver = closed === asks.length;
  root!.classList.toggle('is-going', closed > 0 || out !== null);

  chats.forEach(({ lane, parts, done, end }, chat) => {
    const now = hour.lanes[chat]!;
    parts.forEach(({ element, ask, eyes }, index) => {
      const place = now.parts[index]!;
      element.style.setProperty('--shift', String(place.from - place.now));
      if (!eyes) return;
      element.classList.toggle('is-closed', ask < closed);
      // The one who waits is one: it leaves the gap for the card, and is back there if the hour is wound back.
      const isHere = ask >= closed && ask !== out;
      if (isHere !== eyes.isOut) eyes.play(isHere ? 'climb' : 'sink');
    });
    done.style.setProperty('--shift', String(asItWent.lanes[chat]!.end - now.end));
    end.textContent = clock(now.end);
    lane.classList.toggle('is-asked', out !== null && asks[out]?.chat === chat);
  });

  countTo(hour.waits);
  const minute = out !== null ? askTimes[out]! : isOver ? answered.end : closed > 0 ? askTimes[closed - 1]! + quick : 0;
  lanes.style.setProperty('--at', String(minute));
  time.textContent = markTime.textContent = clock(minute);
  const near = (46 / lanes.clientWidth) * 60;
  marks.forEach((mark, index) => mark.classList.toggle('is-near', (closed > 0 || out !== null) && Math.abs(index * 15 - minute) <= near));
  what.textContent = (out !== null ? saysOf[out] : isOver ? what.dataset.over : closed > 0 ? what.dataset.answered : what.dataset.start) ?? '';
  again.hidden = !isOver;

  window.clearTimeout(finale);
  if (out !== null) card.show(hourCards[out]);
  else if (card.isOut && !isGiven) {
    // Scrolled on, the question is answered as well: with its first answer, the white one.
    const isAnswered = before.out !== null && closed > before.out && card.name === hourCards[before.out];
    const first = card.root.querySelector<HTMLElement>('[data-page].is-in :is([data-kind="main"], .nc__option)');
    if (isAnswered && first?.dataset.answer) card.answer(first.dataset.answer);
    else card.fold();
  }
  // As the last chat ends its line passes at the notch.
  if (isOver) finale = window.setTimeout(() => shown.closed === asks.length && !card.isOut && card.show('last'), 700);
}

// MARK: The scroll holds the state

const canBeLive = window.matchMedia(canRide);
const isLive = () => root!.classList.contains('is-live');
const top = () => track.getBoundingClientRect().top + window.scrollY;
const length = () => track.offsetHeight - stage.offsetHeight;
/** Where the page has to stand for the hour to show `way` steps of its way. */
const goTo = (way: number) => window.scrollTo({ top: top() + (way / ride.steps) * length(), behavior: 'instant' });

let idle = 0;
let frame = 0;
/** A finger has the strip. */
let pull: { x: number; isOn: boolean } | null = null;

function follow(): void {
  frame ||= requestAnimationFrame(() => {
    frame = 0;
    if (!isLive()) return;
    const way = window.scrollY - top();
    const isPinned = way > 1 && way < length() - 1;
    root!.classList.toggle('is-pinned', isPinned);
    show(momentAt((way / length()) * ride.steps));
    next(isPinned);
  });
}

/** Whoever stops between two questions gets the next one all the same: it comes by itself, as at the notch. */
function next(isPinned: boolean): void {
  window.clearTimeout(idle);
  if (!isPinned || calm.isPaused || shown.out !== null || shown.closed === asks.length) return;
  idle = window.setTimeout(() => {
    if (!pull && !document.hidden) goTo(wayTo(shown.closed, false));
  }, 1300);
}

card.onAnswer = ({ card: name, id }) => {
  const which = hourCards.findIndex((one) => one === name);
  // The scroll has moved on already, or it was the line at the end: then nothing was answered.
  if (which < 0 || which !== shown.out) return;
  if (id === 'hide' || id === 'open') {
    window.setTimeout(() => shown.out === which && !card.isOut && card.show(name), 1400);
    return;
  }
  show({ closed: which + 1, out: null }, true);
  live.textContent = (live.dataset.answered ?? '').replace('%', String(hourAt(which + 1).waits));
  goTo(wayTo(which, true));
};

again.addEventListener('click', () => goTo(0.02));

// MARK: The strip can be pulled too

function drag(event: PointerEvent): void {
  const { left, width } = lanes.getBoundingClientRect();
  const minute = ((event.clientX - left) / width) * 60;
  if (minute < askTimes[0]! - 0.4) goTo(0.02);
  else {
    const { which, isAnswered } = momentOf(minute);
    goTo(wayTo(which, isAnswered));
  }
}
strip.addEventListener('pointerdown', (event) => {
  if (event.button === 0 && root.classList.contains('is-pinned')) pull = { x: event.clientX, isOn: false };
});
strip.addEventListener('pointermove', (event) => {
  if (!pull) return;
  if (!pull.isOn && Math.abs(event.clientX - pull.x) > 5) {
    pull.isOn = true;
    strip.setPointerCapture(event.pointerId);
  }
  if (pull.isOn) drag(event);
});
for (const type of ['pointerup', 'pointercancel'] as const) {
  strip.addEventListener(type, () => {
    pull = null;
    follow();
  });
}

// MARK: It begins

let width = window.innerWidth;

/** Whether its words have room on the screen, whichever of them stand there: the visitor may have set them wider or larger. */
function fits(): boolean {
  const { top, bottom } = read.getBoundingClientRect();
  const from = top + parseFloat(getComputedStyle(read).paddingTop);
  const said = what.textContent;
  const above = [what.dataset.start, what.dataset.answered, what.dataset.over, ...saysOf].every((words) => {
    what.textContent = words ?? '';
    return [label, unit, part('now')].map((words) => words.getBoundingClientRect()).every((box) => box.top > from - 6 && box.bottom < bottom + 1);
  });
  what.textContent = said;
  // A chat's name stands at the top of its lane, and how long it waits at the bottom; a line is some pixels higher than its
  // letters.
  const inLanes = chats.every(({ lane }) => {
    const room = lane.getBoundingClientRect();
    const words = [...lane.querySelectorAll('.lane__name, .lane__gap .lane__word')].map((word) => word.getBoundingClientRect());
    return words.every((box) => box.top > room.top - 5 && box.bottom < room.bottom + 5);
  });
  return above && inLanes;
}

/** It moves where it may and has the room. Otherwise it stands there as it went, and under it once more, answered. */
function decide(): void {
  width = window.innerWidth;
  root!.classList.toggle('is-live', canBeLive.matches);
  if (isLive() && !fits()) root!.classList.remove('is-live');
  if (isLive()) return follow();
  show({ closed: 0, out: null });
  root!.classList.remove('is-pinned');
}

/** A phone's bars fold away as it scrolls and come back, and its height goes with them. The hour stays then what it was as the
 * page opened, or the page would jump under the finger: only a turned phone, another window or Reduce Motion changes it. */
canBeLive.addEventListener('change', () => {
  if (window.innerWidth === width && window.matchMedia('(pointer: coarse)').matches && !reduced.matches) return;
  decide();
});
// Its first words never change by themselves: if they do, their letters or the room for them have.
new ResizeObserver(() => isLive() && !fits() && decide()).observe(label);
if (isLive()) card.home(() => goTo(wayTo(Math.max(shown.closed, 0), false)));
window.addEventListener('scroll', follow, { passive: true });
window.addEventListener('resize', () => (window.innerWidth === width ? follow() : decide()));
// Back from another tab, the next question still comes by itself.
document.addEventListener('visibilitychange', follow);
follow();
