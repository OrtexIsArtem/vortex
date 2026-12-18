import { describe, expect, it } from 'vitest';
import { idOf, sectionAt } from './section-spy';

describe('idOf', () => {
  /** A link's hash as the browser gives it (`HTMLAnchorElement.hash`), percent-encoded as a URL's is. */
  const hashOf = (href: string) => new URL(href, 'https://vortex-notch.web.app/de/lock-keyboard-for-cleaning/').hash;

  it('finds a German heading, with letters outside ASCII', () => {
    expect(hashOf('#die-möglichkeiten-im-überblick')).toBe('#die-m%C3%B6glichkeiten-im-%C3%BCberblick');
    expect(idOf(hashOf('#die-möglichkeiten-im-überblick'))).toBe('die-möglichkeiten-im-überblick');
  });

  it('finds a Japanese heading, all of it outside ASCII', () => {
    expect(idOf(hashOf('#キーボードをロックして掃除する手順'))).toBe('キーボードをロックして掃除する手順');
  });

  it('keeps an id that is ASCII, or has a «%» that begins no escape, as written', () => {
    expect(idOf(hashOf('#faq'))).toBe('faq');
    expect(idOf('#100%-safe')).toBe('100%-safe');
  });
});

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
