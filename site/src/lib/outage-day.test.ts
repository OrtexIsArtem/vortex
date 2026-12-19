import { describe, expect, it } from 'vitest';
import { clock, day, momentAt, outages, readoutAt, restingMinute, slotsOf, timeAt } from './outage-day';

const at = (hours: number, minutes = 0) => hours * 60 + minutes;

describe('the day', () => {
  it('has a half-hour for each of its 48', () => {
    expect(day).toHaveLength(48);
  });

  it('has three outages', () => {
    expect(outages(day)).toEqual([
      { from: at(6), to: at(8, 30) },
      { from: at(12), to: at(15, 30) },
      { from: at(18), to: at(21) },
    ]);
  });
});

describe('momentAt', () => {
  it('counts to the end of the half-hours that read the same', () => {
    expect(momentAt(day, at(5))).toMatchObject({ isOn: true, change: at(6) });
    expect(momentAt(day, at(12, 20))).toMatchObject({ isOn: false, change: at(15, 30) });
  });

  it('takes a change at its own minute as come', () => {
    expect(momentAt(day, at(11, 55))).toMatchObject({ isOn: true, change: at(12) });
    expect(momentAt(day, at(12))).toMatchObject({ isOn: false, change: at(15, 30) });
    expect(momentAt(day, at(15, 30))).toMatchObject({ isOn: true, change: at(18) });
  });

  it('counts the yellow as on, and still tells it apart', () => {
    expect(momentAt(day, at(8, 40))).toEqual({ state: 'maybe', isOn: true, change: at(12), possibly: null, lateStart: at(9) });
  });

  it('in the yellow right after an outage, tells when the light may come at the latest: as the yellow ends', () => {
    expect(momentAt(day, at(8, 40)).lateStart).toBe(at(9));
    expect(momentAt(day, at(15, 30)).lateStart).toBe(at(16));
    expect(momentAt(day, at(21, 25)).lateStart).toBe(at(21, 30));
    // A yellow of an hour: the same time in both its half-hours.
    expect(momentAt(slotsOf('X~~..'), at(0, 40)).lateStart).toBe(at(1, 30));
    expect(momentAt(slotsOf('X~~..'), at(1, 10)).lateStart).toBe(at(1, 30));
    // A day that begins in the yellow: the light's time starts at midnight, as the app's periods do.
    expect(momentAt(slotsOf('~~..'), at(0, 40)).lateStart).toBe(at(1));
  });

  it('has no such time once the yellow has ended, nor in a yellow that follows no outage', () => {
    expect(momentAt(day, at(9)).lateStart).toBeNull();
    expect(momentAt(day, at(12, 20)).lateStart).toBeNull();
    expect(momentAt(slotsOf('..~..XX'), at(1, 10)).lateStart).toBeNull();
  });

  it('has none for a yellow alone between two outages, or to the day’s end: the app leaves it out too (Period.lateStart)', () => {
    expect(momentAt(slotsOf('X~X.'), at(0, 40)).lateStart).toBeNull();
    expect(momentAt(slotsOf('XX~~'), at(1, 10)).lateStart).toBeNull();
  });

  it('adds when the power may come instead, the end of the yellow after an outage', () => {
    expect(momentAt(day, at(12, 20)).possibly).toBe(at(16));
    expect(momentAt(day, at(6)).possibly).toBe(at(9));
    // No yellow after this one.
    expect(momentAt(slotsOf('XX..'), 0).possibly).toBeNull();
    // Yellow to the day's end says nothing of when: the app leaves it out too (Period.lateStart).
    expect(momentAt(slotsOf('XX~~'), 0).possibly).toBeNull();
  });

  it('has no change left once the state holds to the end of the day', () => {
    expect(momentAt(day, at(21))).toMatchObject({ isOn: true, change: null });
    expect(momentAt(day, at(23, 55))).toMatchObject({ isOn: true, change: null });
  });
});

describe('readoutAt', () => {
  it('says how long the light is off for, and when it may come instead', () => {
    expect(readoutAt(restingMinute)).toEqual({
      label: 'Світло буде через',
      count: '3:10',
      possibly: 'можливо, через 3:40',
      status: '12:20, світла немає до\u00a015:30',
      value: '12:20, світла немає до\u00a015:30, можливо, до\u00a016:00',
    });
  });

  it('writes the minutes left in two digits', () => {
    expect(readoutAt(at(20, 55)).count).toBe('0:05');
  });

  it('says how long the light is on for', () => {
    expect(readoutAt(at(16, 20))).toEqual({
      label: 'Вимкнуть через',
      count: '1:40',
      possibly: null,
      status: '16:20, світло є до\u00a018:00',
      value: '16:20, світло є до\u00a018:00',
    });
  });

  it('adds, in the yellow right after an outage, that the light may come only as it ends', () => {
    expect(readoutAt(at(8, 40))).toEqual({
      label: 'Вимкнуть через',
      count: '3:20',
      possibly: null,
      status: '08:40, світло є до\u00a012:00, можливо, з\u00a009:00',
      value: '08:40, світло є до\u00a012:00, можливо, з\u00a009:00',
    });
    expect(readoutAt(at(15, 40))).toMatchObject({
      status: '15:40, світло є до\u00a018:00, можливо, з\u00a016:00',
      value: '15:40, світло є до\u00a018:00, можливо, з\u00a016:00',
    });
    expect(readoutAt(at(21, 10))).toEqual({
      label: 'Сьогодні',
      count: 'більше без відключень',
      possibly: null,
      status: '21:10, світло є, можливо, з\u00a021:30',
      value: '21:10, світло є, можливо, з\u00a021:30, сьогодні більше без відключень',
    });
    // Once the yellow has ended, the light is simply on.
    expect(readoutAt(at(9)).status).toBe('09:00, світло є до\u00a012:00');
    expect(readoutAt(at(21, 30)).status).toBe('21:30, світло є');
  });

  it('says so when the day has no more outages', () => {
    expect(readoutAt(at(22, 5))).toEqual({
      label: 'Сьогодні',
      count: 'більше без відключень',
      possibly: null,
      status: '22:05, світло є',
      value: '22:05, світло є, сьогодні більше без відключень',
    });
  });
});

describe('timeAt', () => {
  it('goes from 05:00 to 23:00 in steps of five minutes, and no further', () => {
    expect([-1, 0, 0.5, 1, 2].map((progress) => clock(timeAt(progress)))).toEqual(['05:00', '05:00', '14:00', '23:00', '23:00']);
    expect(timeAt(0.123) % 5).toBe(0);
  });
});
