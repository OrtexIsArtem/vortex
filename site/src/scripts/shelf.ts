// The page's shelf: the visitor's own files, dropped on the notch (scripts/file-drop.ts), newest first. Each arrival flashes
// the notch in the app's colors, blue for the first new file, green for the second, then white, and the closed notch shows
// a tray with their number. Once Home has shown them the count starts over. Of a file only its name is read; an image's
// preview is made in the browser, and nothing is uploaded.
import { flash, setIndicator, type FlashColor } from './notch';

export interface ShelfItem {
  name: string;
  /** An object URL of an image's own picture, made in the browser. */
  preview?: string;
}

type Listener = (items: ShelfItem[]) => void;

const listeners = new Set<Listener>();
let items: ShelfItem[] = [];
/** New files since the last look, for the flash's color. */
let newCount = 0;

export function onShelf(listener: Listener): void {
  listeners.add(listener);
  listener(items);
}

/** Puts files on the shelf; one with a name that is there already takes its place, at the front. */
export function putOnShelf(arrivals: ShelfItem[]): void {
  if (!arrivals.length) return;
  for (const arrival of arrivals) {
    const existing = items.find((item) => item.name === arrival.name);
    if (existing?.preview) URL.revokeObjectURL(existing.preview);
    items = [arrival, ...items.filter((item) => item !== existing)];
    newCount++;
  }
  const color: FlashColor = newCount === 1 ? 'glow-1' : newCount === 2 ? 'glow-2' : 'white';
  flash(color);
  setIndicator('shelf', { right: [{ kind: 'icon', name: 'tray' }, { kind: 'text', text: String(items.length) }], priority: 5 });
  for (const listener of listeners) listener(items);
}

document.addEventListener('vx:close', () => (newCount = 0));

/** The extension, for a tile without a picture: ".aab". */
export function extension(name: string): string {
  const dot = name.lastIndexOf('.');
  return dot > 0 && dot < name.length - 1 ? name.slice(dot).toLowerCase() : '';
}
