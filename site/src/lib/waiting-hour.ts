// The hour on Claude Code's page (components/agents/Hour.astro): three chats from 14:00 on, and the gaps in them where Claude
// stands still until it has an answer. Answered at the notch, a gap closes, and all that comes after it in its chat moves up.
// It is an example, drawn by hand: every number the page says of it is a sum of the parts below, and nothing was measured.
// Pure: the server draws the hour as it went, the script the rest (scripts/agents/hour.ts), and the tests read both.

export interface HourChat {
  /** In minutes from 14:00, as all times here. */
  start: number;
  /** Work, and below zero a wait for an answer, one after the other. */
  parts: readonly number[];
}

export const chats: readonly HourChat[] = [
  { start: 0, parts: [6, -12, 9, -14, 4] },
  { start: 2, parts: [10, -11, 16] },
  { start: 9, parts: [19, -15, 10] },
];

/** The waits in the order their questions come once those before them are answered: the chat, and which of its parts. */
export const asks: readonly { chat: number; part: number }[] = [
  { chat: 0, part: 1 },
  { chat: 1, part: 1 },
  { chat: 0, part: 3 },
  { chat: 2, part: 1 },
];

/** What an answer at the notch takes: half a minute to read it and to click. */
export const quick = 0.5;

export interface HourPart {
  isWait: boolean;
  /** How long it was, and how long it is now. */
  minutes: number;
  long: number;
  /** Where it began, and where it begins now. */
  from: number;
  now: number;
}

export interface HourLane {
  parts: HourPart[];
  end: number;
}

/** The hour with the first `closed` questions answered at the notch: its lanes, the minutes it waits in all, and its end. */
export function hourAt(closed: number): { lanes: HourLane[]; waits: number; end: number } {
  const isClosed = (chat: number, part: number) => asks.findIndex((ask) => ask.chat === chat && ask.part === part) < closed;
  let waits = 0;
  const lanes = chats.map(({ start, parts }, chat) => {
    let [from, now] = [start, start];
    const placed = parts.map((length, part): HourPart => {
      const minutes = Math.abs(length);
      const isWait = length < 0;
      const long = isWait && isClosed(chat, part) ? quick : minutes;
      const place = { isWait, minutes, long, from, now };
      if (isWait) waits += long;
      from += minutes;
      now += long;
      return place;
    });
    return { parts: placed, end: now };
  });
  return { lanes, waits: Math.round(waits), end: Math.max(...lanes.map(({ end }) => end)) };
}

/** By how many minutes the same work is done sooner once every question is answered at the notch, as the clock shows it. */
export const sooner = Math.floor(hourAt(0).end) - Math.floor(hourAt(asks.length).end);

/** When each question comes, those before it answered. */
export const askTimes: readonly number[] = asks.map(({ chat, part }, index) => hourAt(index).lanes[chat]?.parts[part]?.now ?? 0);

/** A minute of the hour on the clock: 14:06. */
export const clock = (minute: number) => `14:${String(Math.floor(minute)).padStart(2, '0')}`;

// MARK: The way through it, as the page scrolls

/** While the hour is pinned, the scroll goes through it, a step for each question: its card is out for the first part of the
 * step, then its gap is closed for the rest. Little more than a screen in all, `step` percent of one for a question: what came
 * of it stands right under it. */
export const ride = { lead: 0.16, out: 0.7, steps: 4.4, step: 22 } as const;

/** Where the hour can be pinned: motion is welcome, and the card, the number and the three chats fit on one screen, beside each
 * other or, on a narrow one, under each other: also between the bars of a phone's browser, which leave 635 px of an iPhone's
 * 812. Elsewhere it stands still. */
export const canRide =
  '(prefers-reduced-motion: no-preference) and (min-width: 900px) and (min-height: 600px), (prefers-reduced-motion: no-preference) and (min-height: 620px)';

export interface HourMoment {
  /** How many questions are answered. */
  closed: number;
  /** The question whose card is out, or none. */
  out: number | null;
}

/** What the hour shows `way` steps after it was pinned. */
export function momentAt(way: number): HourMoment {
  const place = way - ride.lead;
  if (place < 0) return { closed: 0, out: null };
  const which = Math.floor(place);
  if (which >= asks.length) return { closed: asks.length, out: null };
  const isOut = place - which < ride.out;
  return { closed: which + (isOut ? 0 : 1), out: isOut ? which : null };
}

/** How far the way is to a question's card, or to the moment after its answer: a click leads to where the scroll would. */
export function wayTo(which: number, isAnswered: boolean): number {
  return ride.lead + which + (isAnswered ? ride.out + 0.02 : 0.02);
}

/** What a finger on the strip at `minute` points to: the last question that has come by then and, well past it, its answer. */
export function momentOf(minute: number): { which: number; isAnswered: boolean } {
  const which = Math.max(0, askTimes.findLastIndex((time) => minute >= time - 0.4));
  const time = askTimes[which] ?? 0;
  const next = askTimes[which + 1] ?? hourAt(asks.length).end;
  return { which, isAnswered: minute > time + (next - time) * 0.45 };
}
