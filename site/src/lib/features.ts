// The landing's features in its order, each with its anchor and in the page's own words. The landing draws them
// (components/Features.astro), llms.txt describes them and the structured data names them, so none drifts from another.
import type { LocaleCode } from '../copy/locales';
import type { Copy } from '../copy/types';
import type { IconName } from './icons';

const features = [
  { id: 'agents', icon: 'chat', page: 'claude-code-notch' },
  { id: 'ukraine', icon: 'megaphoneLine', page: 'tryvohy-i-svitlo' },
  { id: 'timer', icon: 'timer' },
  { id: 'shelf', icon: 'tray' },
  { id: 'clipboard', icon: 'clipboard' },
  { id: 'screentext', icon: 'textViewfinder' },
  { id: 'tasks', icon: 'checklist' },
  { id: 'keys', icon: 'key' },
  { id: 'keyboard', icon: 'keyboard' },
  { id: 'home', icon: 'grid' },
] as const satisfies readonly { id: keyof Copy['features']; icon: IconName; page?: string }[];

export type FeatureId = (typeof features)[number]['id'];

export interface Feature {
  id: FeatureId;
  icon: IconName;
  /** The page of its own it leads to, by its address (src/content/pages). */
  page?: string;
  label: string;
  title: string;
  body: string;
}

/** The features as the landing in `code` shows them, two in a row; in Ukrainian, Ukraine's comes first. */
export function featuresOf(copy: Copy, code?: LocaleCode): Feature[] {
  const all = features.map((feature) => ({ ...feature, ...copy.features[feature.id] }));
  return code === 'uk' ? all.sort((a, b) => Number(b.id === 'ukraine') - Number(a.id === 'ukraine')) : all;
}

/** What the app does, a line per feature: its name and its claim, but for `except`'s. */
export function featureList(copy: Copy, except?: FeatureId): string[] {
  return featuresOf(copy)
    .filter(({ id }) => id !== except)
    .map(({ label, title }) => `${label}: ${title}`);
}
