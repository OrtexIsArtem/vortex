import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import { de } from '../copy/de';
import { en } from '../copy/en';
import { es } from '../copy/es';
import { fr } from '../copy/fr';
import { ja } from '../copy/ja';
import { ptBr } from '../copy/pt-br';
import { uk } from '../copy/uk';
import { zh } from '../copy/zh';
import { featureList, featuresOf } from './features';

const others = { uk, de, fr, es, ptBr, ja, zh };

describe('featuresOf', () => {
  it('gives each feature its anchor, in the page’s order', () => {
    expect(featuresOf(en, 'en').map(({ id }) => id)).toEqual([
      'agents',
      'ukraine',
      'timer',
      'shelf',
      'clipboard',
      'screentext',
      'tasks',
      'keys',
      'keyboard',
      'home',
    ]);
  });

  it('puts Ukraine’s first on the Ukrainian page alone, and changes nothing else', () => {
    const [first, second, ...rest] = featuresOf(uk, 'uk').map(({ id }) => id);
    expect([first, second]).toEqual(['ukraine', 'agents']);
    expect(rest).toEqual(featuresOf(en, 'en').slice(2).map(({ id }) => id));
    expect(featuresOf(de, 'de')[0]?.id).toBe('agents');
  });
});

describe('featureList', () => {
  it('names every feature the page shows, in its order', () => {
    expect(featureList(en)).toEqual([
      'For Claude Code: Answer Claude Code from the notch.',
      'For Ukraine: Air alerts and power outages.',
      'Timer: A focus timer in your notch.',
      'Shelf: A shelf for files.',
      'Clipboard: Clipboard history, one hover away.',
      "Screen Text: Copy text you can't select.",
      'Tasks: Turn anything on screen into a task.',
      'Keys: Keys Claude Code can use but never see.',
      'Keyboard cleaning: Lock the keyboard to clean it.',
      'Home: Lay out Home your way.',
    ]);
  });

  it('names the same features in every language, in its own words', () => {
    for (const [code, copy] of Object.entries(others)) {
      const list = featureList(copy);
      expect(list, code).toHaveLength(featureList(en).length);
      expect(new Set(list).size, code).toBe(list.length);
      // No sentence of a card is left in English, but for what the app calls itself.
      for (const { id, title, body } of featuresOf(copy)) {
        expect(title, `${code} ${id}`).not.toBe(en.features[id].title);
        expect(body, `${code} ${id}`).not.toBe(en.features[id].body);
      }
    }
    expect(featureList(uk)).toContain('Текст з екрана: Копіюйте текст, який не виділити.');
  });

  it('leaves out the one a page has said already', () => {
    expect(featureList(uk, 'ukraine')).toHaveLength(featureList(uk).length - 1);
  });
});

describe('the features as modules', () => {
  it('are those the app ships (Packages/Package.swift)', () => {
    const manifest = readFileSync(new URL('../../../Packages/Package.swift', import.meta.url), 'utf8');
    const list = /let features: \[String\] = \[([^\]]*)\]/.exec(manifest)?.[1] ?? '';
    const folders = [...list.matchAll(/"(\w+)"/g)].map(([, name]) => name);
    // Two modules go by another name than the feature.
    const named: Record<string, string> = { KeepAwake: 'StayAwake', Outages: 'PowerOutages', Secrets: 'Keys' };
    const shown = en.openSource.figure.modules.map(({ name }) => name.replaceAll(' ', ''));
    expect([...shown].sort()).toEqual(folders.map((folder) => named[folder!] ?? folder).sort());
  });
});
