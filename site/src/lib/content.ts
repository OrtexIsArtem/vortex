// The guides as the site reads them from their collection (content.config.ts): every page with its translations, and
// the links other pages make to them. Which version a link takes is lib/pages.ts's.
import { getCollection, type CollectionEntry } from 'astro:content';
import { defaultLocale, type LocaleCode } from '../copy/locales';
import { countryOf, groupPages, pageKey, pagePath, versionFor } from './pages';

export type Page = CollectionEntry<'pages'>;
/** The landing's features that have guides. */
export type GuidedFeature = NonNullable<Page['data']['feature']>;

/** Every guide, by slug, with its versions by language. */
export async function pageGroups(): Promise<Map<string, Map<LocaleCode, Page>>> {
  return groupPages(await getCollection('pages'));
}

/** The routes' pages: every version in English (`[slug].astro`), or every other (`[locale]/[slug].astro`), but for the
 * pages with a route of their own. */
export async function pageRoutes(english: boolean): Promise<{ lang: LocaleCode; slug: string; entry: Page }[]> {
  const groups = await pageGroups();
  return [...groups.values()].flatMap((versions) =>
    [...versions.entries()]
      .filter(([lang, entry]) => (lang === defaultLocale) === english && !entry.data.ownRoute)
      .map(([, entry]) => ({ ...pageKey(entry.id), entry })),
  );
}

export interface GuideLink {
  href: string;
  /** The page's short name, its H1 and its description. */
  label: string;
  heading: string;
  description: string;
  /** Its language when the page linking to it is in another: the guide exists only in English so far, or in its country's. */
  lang: LocaleCode | undefined;
  feature: GuidedFeature | undefined;
  /** The line that leads to it from the landing in its language. */
  landingLine: string | undefined;
}

/** A link from a page in `code` to a guide's version in `lang`. */
function guideLink(code: LocaleCode, slug: string, lang: LocaleCode, { data }: Page): GuideLink {
  return {
    href: pagePath(lang, slug),
    label: data.label,
    heading: data.heading,
    description: data.description,
    lang: lang === code ? undefined : lang,
    feature: data.feature,
    landingLine: lang === code ? data.landingLine : undefined,
  };
}

/** The guides a page in `code` links to, each in that language when it has it, else in English; oldest first. A guide
 * made for a country is among them only in that country's language. */
export async function guidesFor(code: LocaleCode): Promise<GuideLink[]> {
  const groups = await pageGroups();
  return [...groups.entries()]
    .flatMap(([slug, versions]) => {
      const version = versionFor(versions, code, countryOf(versions));
      return version ? [{ slug, ...version }] : [];
    })
    .sort((a, b) => a.entry.data.published.getTime() - b.entry.data.published.getTime() || a.slug.localeCompare(b.slug))
    .map(({ slug, lang, entry }) => guideLink(code, slug, lang, entry));
}

/** The guides made for a country, which the English pages don't link to: llms.txt lists them, with their language. */
export async function countryGuides(): Promise<(GuideLink & { lang: LocaleCode })[]> {
  const groups = await pageGroups();
  return [...groups.entries()].flatMap(([slug, versions]) =>
    countryOf(versions) ? [...versions].map(([lang, entry]) => ({ ...guideLink(defaultLocale, slug, lang, entry), lang })) : [],
  );
}

/** The way from the landing in `code` to a feature's own page: in that language, else in English, else in the one language
 * the page exists in, as Ukraine's. */
export async function featurePage(code: LocaleCode, slug: string): Promise<GuideLink> {
  const versions = (await pageGroups()).get(slug) ?? new Map<LocaleCode, Page>();
  const [only] = [...versions].map(([lang, entry]) => ({ lang, entry }));
  if (!only) throw new Error(`[pages] the landing leads to ${slug}, which src/content/pages doesn't have`);
  const { lang, entry } = versionFor(versions, code, countryOf(versions)) ?? only;
  return guideLink(code, slug, lang, entry);
}

/** The guides each of the landing's features ends with, for the landing in `code`. */
export async function featureGuides(code: LocaleCode): Promise<Map<string, GuideLink[]>> {
  const features = new Map<string, GuideLink[]>();
  for (const guide of await guidesFor(code)) {
    if (guide.feature) features.set(guide.feature, [...(features.get(guide.feature) ?? []), guide]);
  }
  return features;
}
