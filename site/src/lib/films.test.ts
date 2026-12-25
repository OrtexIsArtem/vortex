import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import { en } from '../copy/en';

// A new take only takes the place of the two files, so what the page relies on is held here.
const folder = new URL('../assets/landing/', import.meta.url);
const names = Object.keys(en.features.films);

/** Where the box named `type` begins its contents: MP4 is boxes, each its size, its four letters and what is in it. */
function box(film: Buffer, type: string, from = 0): number {
  const at = film.indexOf(type, from, 'latin1');
  if (at < 0) throw new Error(`no ${type}`);
  return at + 4;
}

/** A WebP's size, as a still picture without transparency has it (VP8). */
function sizeOf(webp: Buffer): { width: number; height: number } {
  const at = webp.indexOf('VP8 ', 0, 'latin1');
  if (at < 0) throw new Error('not a VP8 picture');
  return { width: webp.readUInt16LE(at + 14) & 0x3fff, height: webp.readUInt16LE(at + 16) & 0x3fff };
}

describe.each(names)('the film %s', (name) => {
  const film = readFileSync(new URL(`${name}.mp4`, folder));
  const poster = readFileSync(new URL(`${name}.webp`, folder));

  it('is as large as its first frame, and small enough to load on the way', () => {
    const avc1 = box(film, 'avc1', box(film, 'stsd'));
    expect(sizeOf(poster)).toEqual({ width: film.readUInt16BE(avc1 + 24), height: film.readUInt16BE(avc1 + 26) });
    expect(film.length).toBeLessThan(500_000);
  });

  it('has sRGB’s own colors, so it is no lighter than its first frame', () => {
    const colr = box(film, 'colrnclx') + 4;
    // Primaries BT.709, transfer sRGB (13), matrix BT.709.
    expect([film.readUInt16BE(colr), film.readUInt16BE(colr + 2), film.readUInt16BE(colr + 4)]).toEqual([1, 13, 1]);
  });

  it('can begin before all of it is there, and has no sound', () => {
    expect(box(film, 'moov')).toBeLessThan(box(film, 'mdat'));
    expect(film.includes('soun', 0, 'latin1')).toBe(false);
  });
});
