// What everything that moves on Claude Code's page asks first: whether motion is welcome, where the pointer is, and what is in
// sight.

export const reduced = window.matchMedia('(prefers-reduced-motion: reduce)');

/** Whether something may move by itself now. */
export const mayMove = (): boolean => !reduced.matches && !document.hidden;

export const wait = (ms: number): Promise<void> => new Promise((resolve) => window.setTimeout(resolve, ms));
/** The next frame, and its time. */
export const nextFrame = (): Promise<number> => new Promise((resolve) => requestAnimationFrame(resolve));

export interface Point {
  x: number;
  y: number;
}

type Watcher = (point: Point | null) => void;
const watchers = new Set<Watcher>();
let point: Point | null = null;
let frame = 0;

function moved(to: Point | null): void {
  point = to;
  frame ||= requestAnimationFrame(() => {
    frame = 0;
    for (const watch of watchers) watch(point);
  });
}
window.addEventListener('pointermove', (event) => event.pointerType === 'mouse' && moved({ x: event.clientX, y: event.clientY }), { passive: true });
document.documentElement.addEventListener('pointerleave', () => moved(null));

/** Calls back once a frame while the pointer moves, with where it is; null once it has left, and on a phone never. */
export function onPointer(watch: Watcher): void {
  watchers.add(watch);
}

/** Calls back as `element` comes into sight or leaves it. */
export function onSight(element: Element, change: (isSeen: boolean, observer: IntersectionObserver) => void, options?: IntersectionObserverInit): void {
  const observer = new IntersectionObserver((entries) => change(entries.at(-1)?.isIntersecting ?? false, observer), options);
  observer.observe(element);
}
