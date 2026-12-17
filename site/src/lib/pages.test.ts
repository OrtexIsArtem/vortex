import { describe, expect, it } from 'vitest';
import { absolute, alternatesOf, countryOf, groupPages, pageKey, pagePath, versionFor } from './pages';

describe('pageKey', () => {
  it('reads the language from the folder and the slug from the file name', () => {
    expect(pageKey('en/claude-code-secrets')).toEqual({ lang: 'en', slug: 'claude-code-secrets' });
    expect(pageKey('pt-br/keyboard-cleaning')).toEqual({ lang: 'pt-br', slug: 'keyboard-cleaning' });
  });

  it('refuses a folder that is not one of the languages', () => {
    expect(() => pageKey('ru/claude-code-secrets')).toThrow(/language/);
    expect(() => pageKey('claude-code-secrets')).toThrow(/language/);
    expect(() => pageKey('en/guides/claude-code-secrets')).toThrow(/language/);
  });

  it('refuses addresses the site already uses, or that are not lowercase words', () => {
    expect(() => pageKey('en/de')).toThrow(/address/);
    expect(() => pageKey('en/404')).toThrow(/address/);
    expect(() => pageKey('en/Claude_Code')).toThrow(/address/);
    expect(() => pageKey('en/-secrets')).toThrow(/address/);
  });
});

describe('pagePath', () => {
  it('puts English at the root and every other language under its code', () => {
    expect(pagePath('en', 'claude-code-secrets')).toBe('/claude-code-secrets/');
    expect(pagePath('de', 'claude-code-secrets')).toBe('/de/claude-code-secrets/');
  });
});

describe('absolute', () => {
  it('is absolute once the site has an address, a path before', () => {
    expect(absolute('/de/x/', new URL('https://vortex-notch.web.app'))).toBe('https://vortex-notch.web.app/de/x/');
    expect(absolute('/de/x/', undefined)).toBe('/de/x/');
  });
});

describe('alternatesOf', () => {
  const href = (code: string) => `https://example.com/${code}/x/`;

  it('lists only the languages the page has, in the site order, with English as x-default', () => {
    expect(alternatesOf(['ja', 'en', 'de'], href)).toEqual({
      links: [
        { code: 'en', href: 'https://example.com/en/x/' },
        { code: 'de', href: 'https://example.com/de/x/' },
        { code: 'ja', href: 'https://example.com/ja/x/' },
      ],
      xDefault: 'https://example.com/en/x/',
    });
  });

  it('gives an English-only page itself as its only language and as x-default', () => {
    expect(alternatesOf(['en'], href)).toEqual({ links: [{ code: 'en', href: 'https://example.com/en/x/' }], xDefault: 'https://example.com/en/x/' });
  });

  it('refuses a page without English', () => {
    expect(() => alternatesOf(['de'], href)).toThrow(/English/);
    expect(() => alternatesOf(['uk'], href)).toThrow(/English/);
  });

  it('gives a page for one country its own language alone, as x-default too', () => {
    expect(alternatesOf(['uk'], href, 'UA')).toEqual({ links: [{ code: 'uk', href: 'https://example.com/uk/x/' }], xDefault: 'https://example.com/uk/x/' });
  });

  it('refuses a page for one country without that country’s language', () => {
    expect(() => alternatesOf(['en'], href, 'UA')).toThrow(/UA.*uk/);
  });
});

describe('groupPages', () => {
  it('groups translations under their slug', () => {
    const groups = groupPages([{ id: 'en/a' }, { id: 'de/a' }, { id: 'en/b' }]);
    expect([...groups.keys()]).toEqual(['a', 'b']);
    expect([...(groups.get('a')?.keys() ?? [])]).toEqual(['en', 'de']);
  });

  it('stops at a translation whose English page is missing', () => {
    expect(() => groupPages([{ id: 'en/a' }, { id: 'de/b' }])).toThrow(/b has no English version/);
    expect(() => groupPages([{ id: 'uk/b', data: {} }])).toThrow(/b has no English version/);
  });

  it('takes a page for one country in that country’s language alone', () => {
    const groups = groupPages([{ id: 'en/a' }, { id: 'uk/b', data: { country: 'UA' } }]);
    expect([...(groups.get('b')?.keys() ?? [])]).toEqual(['uk']);
  });

  it('stops at a page for one country that is in another language, alone or beside its own', () => {
    expect(() => groupPages([{ id: 'de/b', data: { country: 'UA' } }])).toThrow(/de\/b.*UA.*uk/);
    expect(() => groupPages([{ id: 'uk/b', data: { country: 'UA' } }, { id: 'en/b' }])).toThrow(/en\/b.*UA.*uk/);
    expect(() => groupPages([{ id: 'uk/b' }, { id: 'en/b', data: { country: 'UA' } }])).toThrow(/en\/b.*UA.*uk/);
  });
});

describe('countryOf', () => {
  it('reads the country from the page’s versions, and none from a page for everyone', () => {
    expect(countryOf(new Map([['uk', { id: 'uk/b', data: { country: 'UA' } }]] as const))).toBe('UA');
    expect(countryOf(new Map([['en', { id: 'en/a', data: {} }], ['de', { id: 'de/a' }]] as const))).toBeUndefined();
  });
});

describe('versionFor', () => {
  const versions = new Map([
    ['en', 'English page'],
    ['de', 'German page'],
  ] as const);

  it('takes the page in the visitor’s language when it exists', () => {
    expect(versionFor(versions, 'de')).toEqual({ lang: 'de', entry: 'German page' });
  });

  it('falls back to English otherwise', () => {
    expect(versionFor(versions, 'ja')).toEqual({ lang: 'en', entry: 'English page' });
  });

  it('refuses a page without English, whichever language asks for another', () => {
    expect(() => versionFor(new Map([['de', 'German page']] as const), 'ja')).toThrow(/English/);
  });

  it('gives a page for one country to its own language, and nothing to the others', () => {
    const local = new Map([['uk', 'Ukrainian page']] as const);
    expect(versionFor(local, 'uk', 'UA')).toEqual({ lang: 'uk', entry: 'Ukrainian page' });
    expect(versionFor(local, 'en', 'UA')).toBeUndefined();
    expect(versionFor(local, 'de', 'UA')).toBeUndefined();
  });
});
