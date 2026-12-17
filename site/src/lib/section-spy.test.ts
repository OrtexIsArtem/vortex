import { describe, expect, it } from 'vitest';
import { sectionAt } from './section-spy';

describe('sectionAt', () => {
  // A guide's headings: each begins a section that lasts to the next one.
  const headings = [{ top: -300 }, { top: 120 }, { top: 900 }];

  it('is the last one whose top has passed the line', () => {
    expect(sectionAt(headings, 200)).toBe(1);
    expect(sectionAt(headings, 100)).toBe(0);
    expect(sectionAt(headings, 900)).toBe(2);
  });

  it('is none before the first', () => {
    expect(sectionAt([{ top: 400 }, { top: 900 }], 200)).toBe(-1);
    expect(sectionAt([], 200)).toBe(-1);
  });

  it('is none past the end of a section that has one, until the next begins', () => {
    const sections = [
      { top: -900, bottom: -100 },
      { top: 500, bottom: 1300 },
    ];
    expect(sectionAt(sections, 200)).toBe(-1);
    expect(sectionAt(sections, 600)).toBe(1);
  });
});
