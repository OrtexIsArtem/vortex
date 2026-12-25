// The guides' addresses and languages (src/content/pages/<language>/<slug>.md): which page is where, which languages
// it exists in, and which version a page in another language links to. Pure, so the routes, the head, the sitemap and
// the tests share it.
import { defaultLocale, isLocaleCode, localeCodes, pathFor, type LocaleCode } from '../copy/locales';

/** A page's address: lowercase words joined by dashes, the same in every language. */
const slugPattern = /^[a-z0-9]+(?:-[a-z0-9]+)*$/;

/** Addresses the site's root already answers to: a language's landing page, and the page for a missing address. */
const reservedSlugs: ReadonlySet<string> = new Set(['404', ...localeCodes]);

/**
 * The countries a page can be made for (`country` in its frontmatter), each with its language. Such a page, as the one
 * on Ukraine's air alerts and power outages, exists in that language alone, and pages in the others don't link to it, but
 * for its feature's card on the landing.
 * Every other page exists in English first.
 */
const countryLanguages = { UA: 'uk' } as const satisfies Record<string, LocaleCode>;
export type CountryCode = keyof typeof countryLanguages;
export const countryCodes = Object.keys(countryLanguages) as CountryCode[];

/** What the rules read of a page: its id in the collection, and the country it is made for, if any. */
interface PageEntry {
  id: string;
  data?: { country?: CountryCode | undefined };
}

export interface PageKey {
  lang: LocaleCode;
  slug: string;
}

/** A page's language and slug, from its id in the collection: its path, as in `en/claude-code-secrets`. */
export function pageKey(id: string): PageKey {
  const [lang, slug, ...rest] = id.split('/');
  if (!isLocaleCode(lang) || slug === undefined || rest.length > 0) {
    throw new Error(`[pages] ${id}: a page lives at src/content/pages/<language>/<slug>.md, with a language the site has`);
  }
  if (!slugPattern.test(slug) || reservedSlugs.has(slug)) {
    throw new Error(`[pages] ${id}: "${slug}" can't be an address: use lowercase words joined by dashes, not a language code`);
  }
  return { lang, slug };
}

/** A page's path: English under the site's root, every other language under its code, as the landing pages are. */
export function pagePath(lang: LocaleCode, slug: string): string {
  return `${pathFor(lang)}${slug}/`;
}

/** An address as search engines and previews want it: absolute once the site's address is known, its path until then. */
export function absolute(path: string, site: URL | undefined): string {
  return site ? new URL(path, site).href : path;
}

/** One language's version of a page. */
export interface Alternate {
  code: LocaleCode;
  href: string;
}

/**
 * The languages a page exists in, in the site's order of languages, each with its address; and the address that
 * stands for every other language (hreflang x-default): the English one, which every page has; for a page made for a
 * country, its only one.
 */
export function alternatesOf(
  langs: Iterable<LocaleCode>,
  href: (code: LocaleCode) => string,
  country?: CountryCode,
): { links: Alternate[]; xDefault: string } {
  const present = new Set(langs);
  const first = country === undefined ? defaultLocale : countryLanguages[country];
  if (!present.has(first)) {
    throw new Error(country === undefined ? '[pages] a page exists in English first' : `[pages] a page for ${country} exists in ${first}`);
  }
  const links = localeCodes.filter((code) => present.has(code)).map((code) => ({ code, href: href(code) }));
  return { links, xDefault: href(first) };
}

/** The country a page is made for, as its versions say; undefined for every other page. */
export function countryOf(versions: ReadonlyMap<LocaleCode, PageEntry>): CountryCode | undefined {
  return [...versions.values()].find((entry) => entry.data?.country !== undefined)?.data?.country;
}

/** Every page's versions by language, under its slug. The build stops at a page without its English version, and at a
 * page made for a country in any language but that country's. */
export function groupPages<T extends PageEntry>(entries: readonly T[]): Map<string, Map<LocaleCode, T>> {
  const groups = new Map<string, Map<LocaleCode, T>>();
  for (const entry of entries) {
    const { lang, slug } = pageKey(entry.id);
    const versions = groups.get(slug) ?? new Map<LocaleCode, T>();
    versions.set(lang, entry);
    groups.set(slug, versions);
  }
  for (const [slug, versions] of groups) {
    const country = countryOf(versions);
    if (country !== undefined) {
      const only = countryLanguages[country];
      const other = [...versions.keys()].find((lang) => lang !== only);
      if (other !== undefined) {
        throw new Error(`[pages] ${other}/${slug}: a page for ${country} exists in ${only} alone, as src/content/pages/${only}/${slug}.md`);
      }
    } else if (!versions.has(defaultLocale)) {
      throw new Error(`[pages] ${slug} has no English version: add src/content/pages/en/${slug}.md first, or set its \`country\` if it is made for one`);
    }
  }
  return groups;
}

/** The version a page in `code` links to: its own language's when there is one, else the English one; none to a page
 * made for a country, unless `code` is that country's language. */
export function versionFor<T>(
  versions: ReadonlyMap<LocaleCode, T>,
  code: LocaleCode,
  country?: CountryCode,
): { lang: LocaleCode; entry: T } | undefined {
  const own = versions.get(code);
  if (own !== undefined) return { lang: code, entry: own };
  if (country !== undefined) return undefined;
  const english = versions.get(defaultLocale);
  if (english === undefined) throw new Error('[pages] a page exists in English first');
  return { lang: defaultLocale, entry: english };
}
