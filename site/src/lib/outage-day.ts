// The day Ukraine's page plays (components/ukraine/Light.astro): queue 5.1 in Poltava oblast on 2 December 2026, as
// Poltavaoblenergo published it, and what the page says at any minute of it. The rules are the app's
// (Packages/Features/Outages/docs/behavior.md): the yellow, when the power may be off, counts as on, and after an outage
// it adds the later time the power may come, until that time has come. Pure: the page draws one moment of it, and its
// script and the tests the rest.

export type SlotState = 'on' | 'off' | 'maybe';

/** A day as the app's tests write one, a character per half-hour from midnight: "." on, "X" off, "~" maybe. */
export function slotsOf(pattern: string): SlotState[] {
  return [...pattern].map((mark) => (mark === 'X' ? 'off' : mark === '~' ? 'maybe' : 'on'));
}

export const day: readonly SlotState[] = slotsOf('............XXXXX~......XXXXXXX~....XXXXXX~.....');

const slotLength = 30;

/** The slider's step, and the last minute it reaches. */
export const step = 5;
export const lastMinute = day.length * slotLength - step;

/** Where the day stands before the page moves it, without scripts and with Reduce Motion: 12:20, the light off. */
export const restingMinute = 12 * 60 + 20;

export interface Moment {
  /** The half-hour's colour. */
  state: SlotState;
  /** Whether the light is on: the yellow counts as on. */
  isOn: boolean;
  /** The minute of the day when that changes; null once it holds to the day's end. */
  change: number | null;
  /** While the light is off: when it may come instead, the end of the yellow right after the outage. */
  possibly: number | null;
  /** In that yellow, which counts as on: the same time, when the light may come at the latest, while it is still ahead. */
  lateStart: number | null;
}

const isLit = (state: SlotState | undefined) => state !== 'off';

export function momentAt(slots: readonly SlotState[], minute: number): Moment {
  const slot = Math.min(Math.floor(minute / slotLength), slots.length - 1);
  const state = slots[slot] ?? 'on';
  const isOn = isLit(state);
  const lateStart = lateStartAt(slots, slot);
  let next = slot + 1;
  while (next < slots.length && isLit(slots[next]) === isOn) next++;
  if (next === slots.length) return { state, isOn, change: null, possibly: null, lateStart };
  let late = next;
  while (slots[late] === 'maybe') late++;
  return {
    state,
    isOn,
    change: next * slotLength,
    possibly: !isOn && late > next && slots[late] === 'on' ? late * slotLength : null,
    lateStart,
  };
}

/** The end of the yellow that `slot` is in, when that yellow begins the light's time, right after an outage or at the
 * day's start, and ends before it: the app's Period.lateStart, which Home's «Зараз» notes as «можливо з 21:30». */
function lateStartAt(slots: readonly SlotState[], slot: number): number | null {
  if (slots[slot] !== 'maybe') return null;
  let [first, end] = [slot, slot + 1];
  while (slots[first - 1] === 'maybe') first--;
  while (slots[end] === 'maybe') end++;
  return (first === 0 || slots[first - 1] === 'off') && slots[end] === 'on' ? end * slotLength : null;
}

/** The day's outages, from and to in minutes. */
export function outages(slots: readonly SlotState[]): { from: number; to: number }[] {
  const found: { from: number; to: number }[] = [];
  slots.forEach((state, slot) => {
    if (isLit(state)) return;
    const last = found.at(-1);
    if (last?.to === slot * slotLength) last.to += slotLength;
    else found.push({ from: slot * slotLength, to: (slot + 1) * slotLength });
  });
  return found;
}

const pad = (n: number) => String(n).padStart(2, '0');

/** A minute of the day on the clock, as the app writes it: 08:30. */
export const clock = (minute: number) => `${pad(Math.floor(minute / 60))}:${pad(minute % 60)}`;

/** Time left, as the app counts it down: 3:10. */
const left = (minutes: number) => `${Math.floor(minutes / 60)}:${pad(minutes % 60)}`;

export interface Readout {
  label: string;
  count: string;
  possibly: string | null;
  status: string;
  /** All of it in one line, for the slider (`aria-valuetext`). */
  value: string;
}

/** What the page says at `minute` of its day, in the app's words. */
export function readoutAt(minute: number): Readout {
  const { isOn, change, possibly, lateStart } = momentAt(day, minute);
  const now = `${clock(minute)}, ${isOn ? 'світло є' : 'світла немає'}`;
  // A time keeps to its word, so a status that takes two lines on a phone breaks between its parts (\u00a0).
  // In the yellow right after an outage the light may come only as it ends.
  const late = lateStart === null ? '' : `, можливо, з\u00a0${clock(lateStart)}`;
  if (change === null) {
    // The day ends with the light on.
    const rest = 'більше без відключень';
    const status = `${now}${late}`;
    return { label: 'Сьогодні', count: rest, possibly: null, status, value: `${status}, сьогодні ${rest}` };
  }
  const status = `${now} до\u00a0${clock(change)}${late}`;
  return {
    label: isOn ? 'Вимкнуть через' : 'Світло буде через',
    count: left(change - minute),
    possibly: possibly === null ? null : `можливо, через ${left(possibly - minute)}`,
    status,
    value: possibly === null ? status : `${status}, можливо, до\u00a0${clock(possibly)}`,
  };
}

/** The minute that scrolling past the day shows, `progress` of the way from 0 to 1: 05:00 to 23:00. */
export function timeAt(progress: number): number {
  const [from, to] = [5 * 60, 23 * 60];
  return Math.round((from + Math.min(1, Math.max(0, progress)) * (to - from)) / step) * step;
}
