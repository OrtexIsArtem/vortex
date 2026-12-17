import { describe, expect, it } from 'vitest';
import { articleGraph, landingGraph, productGraph, serializeGraph } from './structured';

const home = 'https://vortex-notch.web.app/';
const tags = ['en', 'uk', 'de'];

const article = {
  home,
  landing: home,
  page: `${home}claude-code-secrets/`,
  title: 'Keep Secrets Away from Claude Code · Vortex',
  heading: 'Keep secrets away from Claude Code',
  description: 'How to keep secrets away from Claude Code.',
  label: 'Secrets and Claude Code',
  tag: 'en',
  tags,
  image: `${home}og.png`,
  published: new Date('2026-11-01'),
  modified: new Date('2026-11-03'),
  faq: [{ q: 'Does it work?', a: 'Yes, with `{{name}}` and [a link](https://example.com).' }],
};

const landing = {
  home,
  page: `${home}de/`,
  title: 't',
  description: 'd',
  tag: 'de',
  tags,
  image: `${home}og.png`,
  appVersion: '1.0',
  downloadUrl: 'https://example.com/v.zip',
  licenseUrl: 'https://example.com/LICENSE',
  repoUrl: 'https://example.com/repo',
  features: ['Timer: Ein Fokus-Timer in deiner Notch.', 'Screen Text: Kopiere Text, den du nicht markieren kannst.'],
};

type Node = Record<string, unknown>;
const byType = (graph: object[], type: string) => graph.find((node) => (node as Node)['@type'] === type) as Node | undefined;

describe('articleGraph', () => {
  it('describes the page as an article about the app, by its author, with its dates', () => {
    const node = byType(articleGraph(article), 'TechArticle');
    expect(node).toMatchObject({
      '@id': `${home}claude-code-secrets/#article`,
      headline: 'Keep secrets away from Claude Code',
      inLanguage: 'en',
      datePublished: '2026-11-01',
      dateModified: '2026-11-03',
      author: { '@type': 'Person', name: 'Artem Pronenko' },
      about: { '@id': `${home}#app` },
    });
  });

  it('leads back to the landing in the page’s language', () => {
    const node = byType(articleGraph({ ...article, landing: `${home}de/` }), 'BreadcrumbList');
    expect(node?.itemListElement).toEqual([
      { '@type': 'ListItem', position: 1, name: 'Vortex', item: `${home}de/` },
      { '@type': 'ListItem', position: 2, name: 'Secrets and Claude Code', item: `${home}claude-code-secrets/` },
    ]);
  });

  it('gives the questions as plain text, and none when the page shows none', () => {
    const faq = byType(articleGraph(article), 'FAQPage');
    expect(faq?.mainEntity).toEqual([
      { '@type': 'Question', name: 'Does it work?', acceptedAnswer: { '@type': 'Answer', text: 'Yes, with {{name}} and a link.' } },
    ]);
    expect(byType(articleGraph({ ...article, faq: [] }), 'FAQPage')).toBeUndefined();
  });

  it('shares the site’s node with the landing', () => {
    expect(byType(articleGraph(article), 'WebSite')).toEqual(byType(landingGraph(landing), 'WebSite'));
  });
});

describe('productGraph', () => {
  const picture = { url: `${home}_astro/home.webp`, width: 1360, height: 880, caption: 'Vortex’s Home' };
  const app = { description: 'd', image: `${home}og.png`, appVersion: '1.0', downloadUrl: 'https://example.com/v.zip', licenseUrl: 'l', repoUrl: 'r', features: ['Air Alerts'] };
  const graph = productGraph({ ...article, landing: `${home}uk/`, page: `${home}uk/tryvohy/`, tag: 'uk', picture, app });
  const of = (type: string) => byType(graph, type);

  it('describes a page about the app, with its picture and dates, and no article', () => {
    expect(of('WebPage')).toMatchObject({
      '@id': `${home}uk/tryvohy/#webpage`,
      inLanguage: 'uk',
      about: { '@id': `${home}#app` },
      primaryImageOfPage: { '@type': 'ImageObject', ...picture },
      datePublished: '2026-11-01',
      dateModified: '2026-11-03',
    });
    expect(of('TechArticle')).toBeUndefined();
  });

  it('names the app as the landing does: free, for macOS, without ratings', () => {
    const node = of('SoftwareApplication');
    expect(node).toEqual(byType(landingGraph({ ...landing, ...app }), 'SoftwareApplication'));
    expect(node).toMatchObject({ offers: { price: '0' }, downloadUrl: 'https://example.com/v.zip' });
    expect(node).not.toHaveProperty('aggregateRating');
  });

  it('leads back to the landing and answers the page’s questions, as a guide’s does', () => {
    const guide = articleGraph({ ...article, landing: `${home}uk/`, page: `${home}uk/tryvohy/`, tag: 'uk' });
    expect(of('BreadcrumbList')).toEqual(byType(guide, 'BreadcrumbList'));
    expect(of('FAQPage')).toEqual(byType(guide, 'FAQPage'));
    expect(of('WebSite')).toEqual(byType(guide, 'WebSite'));
  });
});

describe('landingGraph', () => {
  it('names what the app does, in the page’s language, on the app itself', () => {
    const app = byType(landingGraph(landing), 'SoftwareApplication');
    expect(app).toMatchObject({ '@id': `${home}#app`, url: home, featureList: landing.features });
  });
});

describe('serializeGraph', () => {
  it('keeps a < in the text from ending the script', () => {
    const text = serializeGraph([{ name: '</script><b>' }]);
    expect(text).not.toContain('<');
    expect(JSON.parse(text)).toEqual({ '@context': 'https://schema.org', '@graph': [{ name: '</script><b>' }] });
  });
});
