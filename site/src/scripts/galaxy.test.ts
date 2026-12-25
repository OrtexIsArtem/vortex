import { describe, expect, it } from 'vitest';
import { Galaxy, galaxy, idleLook, lookAt, mostDots } from './galaxy';

const half = 340;
const notch = 28;
const picture = (art: Galaxy, time: number, look = idleLook(time), glad = 0, love = 0) => {
  const count = art.picture(time, look, glad, half, notch, love);
  return Array.from({ length: count }, (_, i) => Array.from(art.dots.subarray(4 * i, 4 * i + 4)) as [number, number, number, number]);
};

describe('galaxy', () => {
  const art = new Galaxy();

  it('never has more dots than there is room for, and each is somewhere', () => {
    for (let time = 0; time < 40; time += 0.1) {
      const dots = picture(art, time);
      expect(dots.length).toBeGreaterThan(0);
      expect(dots.length).toBeLessThan(mostDots);
      expect(dots.flat().every(Number.isFinite)).toBe(true);
      expect(dots.every(([, , , light]) => light > 0 && light <= 1)).toBe(true);
    }
  });

  it('begins as a spark that falls out of the notch', () => {
    const lowest = (time: number) => Math.max(...picture(art, time).map(([, y]) => y));
    expect(lowest(0)).toBeLessThan(notch);
    expect(lowest(galaxy.burst - 0.01)).toBeGreaterThan(galaxy.middle - 10);
  });

  it('is the same picture for the same moment', () => {
    const first = picture(art, 12);
    picture(art, 31);
    expect(picture(art, 12)).toEqual(first);
  });

  it('keeps the eyes whole whatever comes and goes, and moves only them after the pointer', () => {
    // Its own dots are of one size, a tenth more while they are fed, and brighter than what is on its way.
    const isEye = ([x, y, size, light]: number[]) => size! > 0.99 && size! < 1.11 && light! > 0.6 && Math.abs(x!) < 60 && Math.abs(y! - galaxy.middle) < 45;
    const inEyes = (time: number) => picture(art, time, { x: 0, y: 0 }).filter(isEye).length;
    for (let time = 4; time < 30; time += 0.5) expect(inEyes(time)).toBeGreaterThan(1000);
    const outside = (x: number) => picture(art, 12, lookAt(x, 300)).filter(([dx]) => Math.abs(dx) > 130);
    expect(outside(-500)).toEqual(outside(500));
  });

  it('can make hearts of the eyes, with a dent above and a tip below', () => {
    const middle = 7.1 * 4.6;
    // The right eye's dots within two points of `across` from its middle, from the highest to the lowest.
    const column = (across: number) =>
      picture(art, 12, { x: 0, y: 0 }, 0, 1)
        .filter(([x, y, size, light]) => size > 0.99 && size < 1.11 && light > 0.6 && Math.abs(x - middle - across) < 2 && Math.abs(y - galaxy.middle) < 45)
        .map(([, y]) => y)
        .sort((a, b) => a - b);
    for (const side of [-14, 14]) {
      expect(column(0)[0]).toBeGreaterThan(column(side)[0]! + 5);
      expect(column(0).at(-1)).toBeGreaterThan(column(side).at(-1)! + 8);
    }
  });
});
