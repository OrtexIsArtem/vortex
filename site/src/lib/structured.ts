// What search engines read about a page (schema.org JSON-LD): the landing's graph, a guide's, and that of a page for a part
// of the app, as Ukraine's. Pure: the head (layouts/Base.astro) serializes it, and the tests read it.
import { inlineText } from './inline';

/** Other apps are called Vortex too: the names people may look this one up by. */
const alternateName = ['Vortex for Mac', 'Vortex notch app'];

const author = { '@type': 'Person', name: 'Artem Pronenko', url: 'https://github.com/OrtexIsArtem' };

/** The site, the same on every page. `home` is the English landing's address, which the site's ids hang on. */
function website(home: string, tags: readonly string[]) {
  return { '@type': 'WebSite', '@id': `${home}#website`, name: 'Vortex', alternateName, url: home, inLanguage: tags };
}

/** What a page says of the app, in its own language. */
export interface AppFacts {
  description: string;
  image: string;
  appVersion: string;
  downloadUrl: string;
  licenseUrl: string;
  repoUrl: string;
  /** What the app does (lib/features.ts). */
  features: readonly string[];
}

/** The app: one thing in every language, so it keeps the English page as its address. */
function application(home: string, o: AppFacts) {
  return {
    '@type': 'SoftwareApplication',
    '@id': `${home}#app`,
    name: 'Vortex',
    alternateName,
    description: o.description,
    url: home,
    image: o.image,
    applicationCategory: 'UtilitiesApplication',
    operatingSystem: 'macOS 14 or later',
    processorRequirements: 'Apple silicon',
    softwareVersion: o.appVersion,
    featureList: o.features,
    downloadUrl: o.downloadUrl,
    license: o.licenseUrl,
    isAccessibleForFree: true,
    offers: { '@type': 'Offer', price: '0', priceCurrency: 'USD' },
    author,
    sameAs: [o.repoUrl],
  };
}

export interface LandingGraph extends AppFacts {
  home: string;
  /** The landing in this page's language. */
  page: string;
  title: string;
  /** This page's language, and every language's (the site's). */
  tag: string;
  tags: readonly string[];
}

/** The landing: the site, this page, the app and its source. The FAQ adds its own (components/Faq.astro). */
export function landingGraph(o: LandingGraph): object[] {
  return [
    website(o.home, o.tags),
    {
      '@type': 'WebPage',
      '@id': `${o.page}#webpage`,
      url: o.page,
      name: o.title,
      description: o.description,
      inLanguage: o.tag,
      isPartOf: { '@id': `${o.home}#website` },
      about: { '@id': `${o.home}#app` },
    },
    application(o.home, o),
    {
      '@type': 'SoftwareSourceCode',
      '@id': `${o.home}#source`,
      name: 'Vortex',
      codeRepository: o.repoUrl,
      programmingLanguage: 'Swift',
      runtimePlatform: 'macOS',
      license: o.licenseUrl,
      targetProduct: { '@id': `${o.home}#app` },
    },
  ];
}

/** What a page under the landing says of itself. */
interface PageFacts {
  home: string;
  /** The landing in this page's language: the breadcrumb's first step. */
  landing: string;
  page: string;
  title: string;
  description: string;
  /** The page's short name: the breadcrumb's last step. */
  label: string;
  tag: string;
  tags: readonly string[];
  published: Date;
  modified: Date;
  /** The questions the page shows; answers with the site's inline marks (lib/inline.ts). */
  faq: readonly { q: string; a: string }[];
}

/** A day, as schema.org reads it: 2026-11-01. */
const day = (date: Date) => date.toISOString().slice(0, 10);

function webPage(o: PageFacts) {
  return {
    '@type': 'WebPage',
    '@id': `${o.page}#webpage`,
    url: o.page,
    name: o.title,
    description: o.description,
    inLanguage: o.tag,
    isPartOf: { '@id': `${o.home}#website` },
    breadcrumb: { '@id': `${o.page}#breadcrumb` },
  };
}

/** The way back to the landing and, when the page shows questions, those questions. */
function wayAndQuestions(o: PageFacts): object[] {
  const way = {
    '@type': 'BreadcrumbList',
    '@id': `${o.page}#breadcrumb`,
    itemListElement: [
      { '@type': 'ListItem', position: 1, name: 'Vortex', item: o.landing },
      { '@type': 'ListItem', position: 2, name: o.label, item: o.page },
    ],
  };
  if (o.faq.length === 0) return [way];
  return [
    way,
    {
      '@type': 'FAQPage',
      '@id': `${o.page}#faq`,
      inLanguage: o.tag,
      isPartOf: { '@id': `${o.page}#webpage` },
      mainEntity: o.faq.map((item) => ({
        '@type': 'Question',
        name: item.q,
        acceptedAnswer: { '@type': 'Answer', text: inlineText(item.a) },
      })),
    },
  ];
}

export interface ArticleGraph extends PageFacts {
  heading: string;
  image: string;
}

/** A guide: the site, the page, the article about the app, the way back and its questions. */
export function articleGraph(o: ArticleGraph): object[] {
  return [
    website(o.home, o.tags),
    { ...webPage(o), mainEntity: { '@id': `${o.page}#article` } },
    {
      '@type': 'TechArticle',
      '@id': `${o.page}#article`,
      headline: o.heading,
      description: o.description,
      inLanguage: o.tag,
      url: o.page,
      image: o.image,
      datePublished: day(o.published),
      dateModified: day(o.modified),
      author,
      mainEntityOfPage: { '@id': `${o.page}#webpage` },
      isPartOf: { '@id': `${o.home}#website` },
      about: { '@id': `${o.home}#app` },
    },
    ...wayAndQuestions(o),
  ];
}

export interface ProductGraph extends PageFacts {
  /** The picture that stands for the page in image search, in words too: its first screen's. */
  picture: { url: string; width: number; height: number; caption: string };
  app: AppFacts;
}

/** A landing for a part of the app, as Ukraine's page: the site, the page, the app, the way back and its questions. */
export function productGraph(o: ProductGraph): object[] {
  return [
    website(o.home, o.tags),
    {
      ...webPage(o),
      about: { '@id': `${o.home}#app` },
      primaryImageOfPage: { '@type': 'ImageObject', ...o.picture },
      datePublished: day(o.published),
      dateModified: day(o.modified),
    },
    application(o.home, o.app),
    ...wayAndQuestions(o),
  ];
}

/** The graph as a <script type="application/ld+json">'s text: a `<` inside can't end the script. */
export function serializeGraph(graph: readonly object[]): string {
  return JSON.stringify({ '@context': 'https://schema.org', '@graph': graph }).replace(/</g, '\\u003c');
}
