// What everything that moves on Claude Code's page asks first: whether motion is welcome, whether the visitor has paused the
// page's example, where the pointer is, and what is in sight.

export const reduced = window.matchMedia('(prefers-reduced-motion: reduce)');

/** The visitor's pause, on the first screen: it holds for the whole page. */
export const calm = { isPaused: false };

/** Whether something may move by itself now. */
export const mayMove = (): boolean => !reduced.matches && !calm.isPaused && !document.hidden;

export const wait = (ms: number): Promise<void> => new Promise((resolve) => window.setTimeout(resolve, ms));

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

/** One step after another, on a clock that stands still whenever the example does: what is left of a wait is kept. */
export class Steps {
  private step: (() => void) | null = null;
  private left = 0;
  private since = 0;
  private timer = 0;
  private isRunning = false;

  /** In `ms` of the clock's time, `step`; in place of whatever was to come. */
  then(ms: number, step: () => void): void {
    this.stop();
    this.step = step;
    this.left = ms;
    if (this.isRunning) this.arm();
  }

  stop(): void {
    window.clearTimeout(this.timer);
    this.step = null;
  }

  run(is: boolean): void {
    if (is === this.isRunning) return;
    this.isRunning = is;
    if (!this.step) return;
    if (is) this.arm();
    else {
      window.clearTimeout(this.timer);
      this.left -= performance.now() - this.since;
    }
  }

  private arm(): void {
    this.since = performance.now();
    this.timer = window.setTimeout(() => {
      const { step } = this;
      this.step = null;
      step?.();
    }, this.left);
  }
}
