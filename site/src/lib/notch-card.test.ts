import { describe, expect, it } from 'vitest';
import { inOrder, isLong, sidesAt, type CardButton } from './notch-card';

const open: CardButton = { id: 'open', kind: 'open', title: 'Open chat' };
const write: CardButton = { id: 'write', kind: 'write', title: 'Other…' };
const deny: CardButton = { id: 'deny', kind: 'other', title: 'Deny' };
const allow: CardButton = { id: 'allow', kind: 'main', title: 'Allow' };

describe('inOrder', () => {
  it('has the main answer white, and the way to the chat and own words as bare words', () => {
    expect(inOrder({ title: '', buttons: [open, write, deny, allow] })).toEqual({ main: allow, others: [deny], write, open });
  });

  it('has the way to the chat white where nothing here is the main answer, as on a plan', () => {
    expect(inOrder({ title: '', buttons: [open, deny] })).toEqual({ main: open, others: [deny], write: undefined, open: undefined });
    expect(inOrder({ title: '', buttons: [open] }).main).toBe(open);
  });

  it('has own words white where nothing else is proposed', () => {
    expect(inOrder({ title: '', buttons: [open, write] })).toEqual({ main: write, others: [], write: undefined, open });
  });

  it('has nothing white under rows: they are the answers there', () => {
    expect(inOrder({ title: '', rows: [{ id: 'a', title: 'A' }], buttons: [open, write] })).toEqual({ main: undefined, others: [], write, open });
  });
});

describe('isLong', () => {
  const lines = Array.from({ length: 11 }, () => ({ text: 'npm test' }));

  it('is a box with more lines than it has room for', () => {
    expect(isLong({ title: '', box: { lines, rows: 8 } })).toBe(true);
    expect(isLong({ title: '', box: { lines, rows: 11 } })).toBe(false);
    expect(isLong({ title: '', box: { lines } })).toBe(false);
    expect(isLong({ title: '' })).toBe(false);
  });
});

describe('sidesAt', () => {
  it('is ahead of the lower edge all the way, and there with it', () => {
    expect([0, 1].map(sidesAt)).toEqual([0, 1]);
    for (const progress of [0.1, 0.5, 0.9]) expect(sidesAt(progress)).toBeGreaterThan(progress);
  });

  it('stays at the full width while the edge springs past its place', () => {
    expect(sidesAt(1.08)).toBe(1);
    expect(sidesAt(-0.02)).toBe(0);
  });
});
