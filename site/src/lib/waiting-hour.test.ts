import { describe, expect, it } from 'vitest';
import { asks, askTimes, chats, clock, hourAt, momentAt, momentOf, ride, wayTo } from './waiting-hour';

const worked = (parts: readonly number[]) => parts.filter((minutes) => minutes > 0).reduce((sum, minutes) => sum + minutes, 0);

describe('the hour', () => {
  it('starts at 14:00 with three chats, and has a question for every wait in it', () => {
    const waits = chats.flatMap(({ parts }, chat) => parts.flatMap((minutes, part) => (minutes < 0 ? [{ chat, part }] : [])));
    expect(chats).toHaveLength(3);
    expect(asks).toHaveLength(waits.length);
    expect(waits).toEqual(expect.arrayContaining(asks.map(({ chat, part }) => ({ chat, part }))));
    expect(Math.min(...chats.map(({ start }) => start))).toBe(0);
  });

  it('fits on its strip as it went, to 15:00', () => {
    expect(hourAt(0).end).toBeLessThan(60);
  });
});

describe('hourAt', () => {
  it('adds up the waits: every answer at the notch takes one away but for half a minute', () => {
    expect([0, 1, 2, 3, 4].map((closed) => hourAt(closed).waits)).toEqual([52, 41, 30, 17, 2]);
  });

  it('is done sooner with every answer, with the same work', () => {
    expect([0, 4].map((closed) => clock(hourAt(closed).end))).toEqual(['14:53', '14:38']);
    expect([0, 4].map((closed) => hourAt(closed).lanes.map(({ end }) => clock(end)))).toEqual([
      ['14:45', '14:39', '14:53'],
      ['14:20', '14:28', '14:38'],
    ]);
    for (const { parts } of hourAt(4).lanes) expect(parts.filter(({ isWait }) => isWait).every(({ long }) => long === 0.5)).toBe(true);
    hourAt(4).lanes.forEach(({ end }, index) => {
      const { start, parts } = chats[index]!;
      expect(end - start).toBe(worked(parts) + 0.5 * parts.filter((minutes) => minutes < 0).length);
    });
  });

  it('keeps where each part was, and tells where it is now', () => {
    const lane = hourAt(1).lanes[0]!;
    expect(lane.parts.map(({ from }) => from)).toEqual([0, 6, 18, 27, 41]);
    expect(lane.parts.map(({ now }) => now)).toEqual([0, 6, 6.5, 15.5, 29.5]);
  });
});

describe('askTimes', () => {
  it('has each question come later than the last one was answered', () => {
    expect(askTimes.map(clock)).toEqual(['14:06', '14:12', '14:15', '14:28']);
    askTimes.slice(1).forEach((time, index) => expect(time).toBeGreaterThan(askTimes[index]! + 0.5));
  });
});

describe('the ride through it', () => {
  it('takes no more than two screens of scrolling', () => {
    expect(ride.steps * ride.step).toBeLessThanOrEqual(200);
  });

  it('brings out a card, closes its gap, and goes on to the next', () => {
    expect(momentAt(0)).toEqual({ closed: 0, out: null });
    expect(momentAt(ride.lead + 0.01)).toEqual({ closed: 0, out: 0 });
    expect(momentAt(ride.lead + ride.out + 0.01)).toEqual({ closed: 1, out: null });
    expect(momentAt(ride.lead + 3.01)).toEqual({ closed: 3, out: 3 });
    expect(momentAt(ride.steps)).toEqual({ closed: 4, out: null });
    expect(momentAt(-1)).toEqual({ closed: 0, out: null });
  });

  it('stands still for a while once all is answered, before the page goes on', () => {
    expect(ride.steps - (ride.lead + asks.length - 1 + ride.out)).toBeGreaterThan(0.5);
  });

  it('leads a click to the same place as the scroll', () => {
    asks.forEach((_, which) => {
      expect(momentAt(wayTo(which, false))).toEqual({ closed: which, out: which });
      expect(momentAt(wayTo(which, true))).toEqual({ closed: which + 1, out: null });
      expect(wayTo(which, true)).toBeLessThan(ride.steps);
    });
  });
});

describe('momentOf', () => {
  it('finds the question under a finger on the strip, and what comes after its answer', () => {
    expect(momentOf(2)).toEqual({ which: 0, isAnswered: false });
    expect(momentOf(6)).toEqual({ which: 0, isAnswered: false });
    expect(momentOf(10)).toEqual({ which: 0, isAnswered: true });
    expect(momentOf(12.2)).toEqual({ which: 1, isAnswered: false });
    expect(momentOf(59)).toEqual({ which: 3, isAnswered: true });
  });
});
