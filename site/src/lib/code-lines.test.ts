import { describe, expect, it } from 'vitest';
import { codeLines } from './code-lines';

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

  it('is written from its left side to its right one, so a gap beside it has an edge', () => {
    for (const seed of [31, 48, 65]) {
      const words = all(seed, 380, 8);
      expect(Math.min(...words.map(({ from }) => from))).toBe(0);
      expect(Math.max(...words.map(({ to }) => to))).toBeGreaterThan(350);
    }
  });
});
