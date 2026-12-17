// The site's long-form pages, in Markdown: src/content/pages/<language>/<slug>.md. The folder is the page's language
// and the file name its address, the same in every language (/claude-code-secrets/, /de/claude-code-secrets/). A page
// exists in English first; a translation is the same file name under another language's folder. Only a page made for one
// country (`country`) exists in that country's language alone.
import { defineCollection } from 'astro:content';
import { glob } from 'astro/loaders';
import { z } from 'astro/zod';
import { countryCodes } from './lib/pages';

const pages = defineCollection({
  loader: glob({
    pattern: '**/*.md',
    base: './src/content/pages',
    // The path, never a `slug` in the frontmatter: a page's translations share its slug, so it can't be the id.
    generateId: ({ entry }) => entry.replace(/\.md$/, ''),
  }),
  schema: ({ image }) => z.strictObject({
    /** The page's <title> as search results show it, the site's name included: 60 characters at most. */
    title: z.string().min(1).max(60),
    /** The search result's snippet and the social preview's text: 160 characters at most. */
    description: z.string().min(50).max(160),
    /** The page's one H1, and the landing's link to it. The body starts at ## (H2). */
    heading: z.string().min(1).max(90),
    /** A short name for the page in the breadcrumb, the footer's Guides and the landing's link to it. */
    label: z.string().min(1).max(40),
    published: z.coerce.date(),
    /** When the page last changed in substance; search engines and the page itself show it. */
    updated: z.coerce.date(),
    /** The landing chapter the page belongs to: that chapter links to it at its end. */
    chapter: z.enum(['timer', 'clipboard', 'shelf', 'tasks', 'keys', 'keyboard']).optional(),
    /** The one country the page is for, as `UA`: it exists in that country's language alone (lib/pages.ts). */
    country: z.enum(countryCodes).optional(),
    /** The line that leads here from the landing in the page's language, under its download button. */
    landingLine: z.string().min(1).max(80).optional(),
    /** A first screen that shows the app: after the text's first paragraph, the download button and a short silent clip
     * that loops (components/GuideHero.astro). Both files lie next to the page, in a folder by its name. */
    hero: z
      .strictObject({
        /** H.264 in an .mp4, for every browser. */
        clip: z.string().regex(/\.mp4$/),
        /** The clip's first frame: what search engines see, and visitors who asked for less motion. */
        poster: image(),
        /** What the poster shows, in words. */
        alt: z.string().min(1),
        /** A line under the clip: that it is a recording, say, and whose data it shows. */
        note: z.string().min(1).optional(),
      })
      .optional(),
    /** The page's own picture for messengers and social networks, 1200 × 630, drawn into public/ by og/render.mjs, and
     * what it shows in words; the site's og.png when left out. */
    preview: z.strictObject({ image: z.string().regex(/^[a-z0-9-]+\.png$/), alt: z.string().min(1) }).optional(),
    /** The page's own questions, shown under its text and given to search engines as FAQPage. Answers take `code` and
     * [links](https://…), as the landing's do. */
    faq: z
      .array(z.strictObject({ q: z.string().min(1), a: z.string().min(1) }))
      .max(9)
      .default([]),
  }),
});

export const collections = { pages };
