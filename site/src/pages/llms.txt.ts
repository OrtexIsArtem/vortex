// What the product is, for AI search and assistants (llmstxt.org): written from the English page's own words, so it
// never drifts from the site, each part linking to its place on the page; then the English guides, by their own words, and
// those for one country, in its language.
import type { APIRoute } from 'astro';
import { en } from '../copy/en';
import { defaultLocale, localeByCode, locales, pathFor } from '../copy/locales';
import { appVersion, buildUrl, contributingUrl, downloadUrl, licenseUrl, releasesUrl, repoUrl, widgetsUrl } from '../lib/app';
import { countryGuides, guidesFor } from '../lib/content';
import { chaptersOf } from '../lib/features';
import { inlineText } from '../lib/inline';

export const GET: APIRoute = async ({ site }) => {
  const languages = new Intl.DisplayNames('en', { type: 'language' });
  const guides = [
    ...(await guidesFor(defaultLocale)).map((guide) => ({ ...guide, note: '' })),
    ...(await countryGuides()).map((guide) => ({ ...guide, note: ` (in ${languages.of(localeByCode(guide.lang).tag)})` })),
  ];
  const url = (path: string) => (site ? new URL(path, site).href : path);
  // A part of the English page.
  const at = (id: string) => url(`${pathFor(defaultLocale)}#${id}`);
  // A chapter's small print, as "Reads text in English, Ukrainian and Russian.", follows its facts.
  const chapters = chaptersOf(en).map(({ id, chapter }) => ({ id, chapter, note: 'note' in chapter ? ` ${chapter.note}` : '' }));
  const choose = en.choose;
  const text = [
    '# Vortex',
    '',
    `> ${en.meta.description}`,
    '',
    `${en.hero.tagline} ${en.hero.lead}`,
    '',
    `Version ${appVersion}. macOS 14 or later, on Apple silicon (M1 and later). Free and open source under the GPLv3 license. Intel Macs aren't supported.`,
    '',
    '## Features',
    '',
    ...chapters.map(
      ({ id, chapter, note }) => `- [${chapter.label}](${at(id)}): ${chapter.title} ${chapter.body} (${chapter.facts.join('; ')}.)${note}`,
    ),
    `- [${choose.title.replace(/\.$/, '')}](${at('choose')}): ${choose.titleQuiet} ${choose.body} ${choose.facts.map((fact) => `${fact.label}, ${fact.text}.`).join(' ')}`,
    ...en.more.items.map((item) => `- [${item.title.replace(/\.$/, '')}](${at('more')}): ${inlineText(item.text)}`),
    '',
    '## Privacy',
    '',
    `- [${en.privacy.title} ${en.privacy.titleQuiet}](${at('privacy')}): ${en.privacy.body}`,
    ...en.privacy.facts.map((fact) => `- ${fact.label}: ${inlineText(fact.text)}`),
    '',
    '## Install',
    '',
    `- [Download](${downloadUrl}): ${en.download.meta(appVersion)}`,
    ...en.download.steps.map((step, index) => `- First launch, step ${index + 1}: ${step}`),
    `- ${en.download.terminal} \`${en.download.install}\``,
    `- [Build it yourself](${buildUrl}): ${en.openSource.commands.map((command) => `\`${command}\``).join(', ')}. You need Xcode.`,
    '',
    '## Questions',
    '',
    ...en.faq.items(contributingUrl, widgetsUrl).map((item) => `- [${item.q}](${at('faq')}): ${inlineText(item.a)}`),
    '',
    ...(guides.length > 0 ? ['## Guides', '', ...guides.map((guide) => `- [${guide.heading}](${url(guide.href)})${guide.note}: ${guide.description}`), ''] : []),
    '## Links',
    '',
    `- [Website](${url(pathFor(defaultLocale))}): English`,
    `- [Source code](${repoUrl})`,
    `- [Releases](${releasesUrl})`,
    `- [How to contribute](${contributingUrl})`,
    `- [License: GPLv3](${licenseUrl})`,
    '',
    '## Optional',
    '',
    ...locales.filter((locale) => locale.code !== defaultLocale).map((locale) => `- [${locale.name}](${url(pathFor(locale.code))})`),
    '',
  ].join('\n');
  return new Response(text, { headers: { 'Content-Type': 'text/plain; charset=utf-8' } });
};
