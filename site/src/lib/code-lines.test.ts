import { describe, expect, it } from 'vitest';
import { codeLines, endOfWork } from './code-lines';

/** Every word drawn: its row, where it begins and where it ends. */
const wordsOf = (d: string) => [...d.matchAll(/M([\d.]+) ([\d.]+)h([\d.]+)/g)].map(([, x, y, long]) => ({ row: Math.floor(Number(y)), from: Number(x), to: Number(x) + Number(long) }));
const all = (seed: number, width: number, rows: number) => Object.values(codeLines(seed, width, rows)).flatMap(wordsOf);

describe('codeLines', () => {
  it('is the same picture for the same seed, and another for another', () => {
    expect(codeLines(7, 400, 8)).toEqual(codeLines(7, 400, 8));
    expect(codeLines(7, 400, 8)).not.toEqual(codeLines(8, 400, 8));
  });

  it('stays within its width and its rows, from the shortest work of the hour to the longest', () => {
    for (const width of [80, 120, 180, 320, 380, 1600]) {
      for (const seed of [1, 2, 3, 4, 5]) {
        for (const { row, from, to } of all(seed, width, 8)) {
          expect(from).toBeGreaterThanOrEqual(0);
          expect(to).toBeLessThanOrEqual(width + 0.2);
          expect(row).toBeLessThan(8);
        }
      }
    }
  });

  it('lies in lines: no two words of a row touch', () => {
    const rows = Map.groupBy(all(3, 380, 8), ({ row }) => row);
    for (const words of rows.values()) {
      const sorted = words.toSorted((a, b) => a.from - b.from);
      sorted.slice(1).forEach((word, index) => expect(word.from - (sorted[index]?.to ?? 0)).toBeGreaterThan(5));
    }
  });

  it('breaks off no thinner than one sees a column', () => {
    for (const seed of [101, 102, 103]) {
      // A column begins where there was nothing in any row for a while.
      const words = all(seed, 1600, 12).toSorted((a, b) => a.from - b.from);
      let reached = -100;
      const starts = words.filter(({ from, to }) => {
        const begins = from - reached > 19;
        reached = Math.max(reached, to);
        return begins;
      });
      expect(starts.length).toBeGreaterThan(8);
      for (let long = 40; long < 1500; long += 7) {
        const end = endOfWork(seed, 1600, long);
        expect(end).toBeLessThanOrEqual(long);
        expect(end).toBeGreaterThan(long - 41);
        const last = starts.findLast(({ from }) => from < end)?.from ?? 0;
        expect(end - last, `${long} of seed ${seed}`).toBeGreaterThan(19);
      }
    }
  });

  it('is written from its left side to its right one, so a gap beside it has an edge', () => {
    for (const seed of [31, 48, 65]) {
      const words = all(seed, 380, 8);
      expect(Math.min(...words.map(({ from }) => from))).toBe(0);
      expect(Math.max(...words.map(({ to }) => to))).toBeGreaterThan(350);
    }
  });
});
