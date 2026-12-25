// The page's clipboard history, on Home behind the notch: a few sample copies, then whatever the visitor copies on the page.
// Like the app, it keeps the newest first, and Vortex's own copies are not recorded again. Every item copies what it shows,
// so the samples are only what a web page can put on the clipboard: text and a picture, never a file.
import { basePath } from '../copy/locales';
import { copy } from './copy';

export interface CopyItem {
  id: number;
  kind: 'text' | 'code' | 'link' | 'image' | 'secret';
  /** What the row shows: the text, a link's title, or for an image the app's word for one. */
  text: string;
  /** A link's host, or nothing. */
  detail?: string;
  /** What a click copies: the text, or for an image the address of its picture, a PNG on this site. */
  value: string;
}

type Listener = (items: CopyItem[]) => void;

/** How many copies the page keeps: a few more than Home has rows for. */
const keep = 10;
const listeners = new Set<Listener>();
let nextId = 1;

let items: CopyItem[] = [
  { id: nextId++, kind: 'text', text: copy.demo.note, value: copy.demo.note },
  { id: nextId++, kind: 'link', text: 'OrtexIsArtem/vortex', detail: 'github.com', value: 'https://github.com/OrtexIsArtem/vortex' },
  // The Vortex logo, which a click copies as a picture (og/render.mjs draws it).
  { id: nextId++, kind: 'image', text: copy.demo.image, value: `${basePath}vortex-logo.png` },
  { id: nextId++, kind: 'secret', text: 'correct horse battery staple', value: 'correct horse battery staple' },
  // A command reads the same in every language.
  { id: nextId++, kind: 'code', text: 'git switch -c feature/offline-mode', value: 'git switch -c feature/offline-mode' },
  { id: nextId++, kind: 'code', text: 'brew install xcodegen', value: 'brew install xcodegen' },
];

/** Puts `item` at the top, new or not, and lets the oldest go when there are too many. */
function putFirst(item: CopyItem): void {
  items = [item, ...items.filter((other) => other !== item)].slice(0, keep);
  for (const listener of listeners) listener(items);
}

export function onClipboard(listener: Listener): () => void {
  listeners.add(listener);
  listener(items);
  return () => listeners.delete(listener);
}

/** Records a copy; copying something already there moves it to the top instead. */
export function record(text: string): void {
  const value = text.trim();
  if (!value) return;
  const existing = items.find((item) => item.kind !== 'image' && item.value === value);
  putFirst(existing ?? { id: nextId++, kind: 'text', text: value.slice(0, 400), value });
}

/** Copies an item again, as a click does: text as text, an image as its PNG. The page's own copies are not recorded
 *  again. False when the browser keeps its clipboard to itself, as Firefox before 127 does with pictures. */
export async function copyAgain(id: number): Promise<boolean> {
  const item = items.find((candidate) => candidate.id === id);
  if (!item) return false;
  try {
    if (item.kind === 'image') {
      if (typeof ClipboardItem === 'undefined') return false;
      // The write starts within the click, the only time Safari lets a page copy, and waits there for the picture.
      const picture = fetch(item.value).then(async (response) => {
        if (!response.ok) throw new Error(`The picture is missing: ${response.status}`);
        return new Blob([await response.arrayBuffer()], { type: 'image/png' });
      });
      await navigator.clipboard.write([new ClipboardItem({ 'image/png': picture })]);
    } else {
      await navigator.clipboard.writeText(item.value);
    }
  } catch {
    return false;
  }
  putFirst(item);
  return true;
}

// What the visitor copies on this page joins the history.
document.addEventListener('copy', () => {
  const selection = document.getSelection()?.toString() ?? '';
  window.setTimeout(() => record(selection));
});
