// What moves as the landing opens (components/Hero.astro), in one of two ways until one of them is chosen: the galaxy of the
// app's first page, or, at ?opening=lines, the streaks that run into the notch. The words wait for neither. It goes on by
// itself, so there is a button that stops it; out of sight and behind the open window it stands still.
import { Galaxy, galaxy, idleLook, lookAt, wobble, type Look } from './galaxy';
import { endIntro, setGulp } from './notch';
import { drawStreaks } from './vortex-art';

const clamp = (value: number, min = 0, max = 1) => Math.min(max, Math.max(min, value));
const ease = (x: number) => clamp(x) * clamp(x) * (3 - 2 * clamp(x));

interface Opening {
  /** Takes the canvas's size, in CSS pixels. */
  resize(width: number, height: number): void;
  /** Goes on by `seconds` and draws. */
  draw(context: CanvasRenderingContext2D, seconds: number): void;
  /** Puts it where it stands still: with Reduce Motion, or for one who comes back to the page's middle. */
  settle(): void;
  /** Where the pointer is on the screen, or null once it has left. */
  point(at: { x: number; y: number } | null): void;
  /** Whether anything of it can be seen now. */
  isSeen(): boolean;
}

/** The galaxy between the notch and the word, as on the app's first page. */
class GalaxyOpening implements Opening {
  private art: Galaxy | null = null;
  private width = 0;
  private height = 0;
  private scale = 1;
  private time = 0;
  private look: Look = { x: 0, y: 0 };
  private speed: Look = { x: 0, y: 0 };
  private glad = 0;
  private pointer: { x: number; y: number; since: number } | null = null;
  /** The pointer is on the main button: they look down at it and smile, as in the app. */
  isOnButton = false;

  resize(width: number, height: number): void {
    this.width = width;
    this.height = height;
    this.scale = height / galaxy.height;
    // A small picture is as dense with fewer stars.
    this.art ??= new Galaxy(clamp(0.2 + 0.8 * this.scale, 0.6, 1));
  }

  settle(): void {
    this.time = 12;
  }

  point(at: { x: number; y: number } | null): void {
    this.pointer = at && { x: (at.x - innerWidth / 2) / this.scale, y: (at.y + scrollY) / this.scale, since: this.time };
  }

  isSeen(): boolean {
    return scrollY < this.height;
  }

  draw(context: CanvasRenderingContext2D, seconds: number): void {
    this.time += seconds;
    // A pointer at rest is of no interest any more after a while.
    const { time, pointer, look, speed } = this;
    const target = this.isOnButton ? { x: 0, y: 1 } : pointer && time - pointer.since < 3 ? lookAt(pointer.x, pointer.y) : idleLook(time);
    for (const axis of ['x', 'y'] as const) {
      speed[axis] += ((target[axis] - look[axis]) * 190 - speed[axis] * 21) * seconds;
      look[axis] += speed[axis] * seconds;
    }
    this.glad += ((this.isOnButton ? 1 : 0) - this.glad) * Math.min(1, 16 * seconds);
    // The notch gives as the spark leaves it.
    if (seconds > 0 && time < 1.5) setGulp(wobble(time) * Math.exp(-time));

    context.save();
    context.clearRect(0, 0, this.width, this.height);
    context.translate(this.width / 2, 0);
    context.scale(this.scale, this.scale);
    this.art?.draw(context, time, look, this.glad, this.width / 2 / this.scale);
    context.restore();
  }
}

/** The streaks that run down spirals into the notch: faint and slow by themselves, stronger and faster near the pointer. */
class LinesOpening implements Opening {
  private width = 0;
  private height = 0;
  private notch = 32;
  private time = 0;
  private phase = 0;
  private strength = 0;
  /** How near the pointer is, 0 to 1, and how much of that they have taken in. */
  private near = 0;
  private pull = 0;

  /** How strongly they show by themselves. */
  private static readonly rest = 0.55;
  /** How far the pull reaches from the notch, in px. */
  private static readonly reach = 520;

  constructor(private readonly canvas: HTMLCanvasElement) {}

  resize(width: number, height: number): void {
    this.width = width;
    this.height = height;
    this.notch = parseFloat(getComputedStyle(document.documentElement).getPropertyValue('--notch-h')) || 32;
  }

  settle(): void {
    this.time = 12;
    this.phase = 0.4;
    this.strength = LinesOpening.rest;
  }

  point(at: { x: number; y: number } | null): void {
    this.near = at ? clamp(1 - Math.hypot(at.x - innerWidth / 2, (at.y - this.notch / 2) * 1.3) / LinesOpening.reach) : 0;
  }

  /** They hang from the notch, which stays, and are gone before the next section comes. */
  private get fade(): number {
    return 1 - clamp(scrollY / (innerHeight * 0.7));
  }

  isSeen(): boolean {
    return this.fade > 0;
  }

  draw(context: CanvasRenderingContext2D, seconds: number): void {
    this.time += seconds;
    this.pull += (Math.pow(this.near, 1.3) - this.pull) * (1 - Math.exp(-seconds * 2.6));
    const wanted = LinesOpening.rest + (1 - LinesOpening.rest) * this.pull;
    this.strength += (wanted - this.strength) * (1 - Math.exp(-seconds * 1.8));
    this.phase += seconds * ease(this.time / 3) * (0.05 + 0.45 * this.pull);
    this.canvas.style.opacity = this.fade.toFixed(3);
    context.clearRect(0, 0, this.width, this.height);
    drawStreaks(
      context,
      { cx: this.width / 2, cy: this.notch / 2, width: this.width, height: this.height },
      { count: 22, strength: this.strength, phase: this.phase, reach: Math.min(Math.max(innerWidth, innerHeight) * 0.5, 720), pieces: 28 },
    );
  }
}

const hero = document.querySelector<HTMLElement>('[data-hero]');
const canvas = hero?.querySelector<HTMLCanvasElement>('[data-opening-art]');
const toggle = hero?.querySelector<HTMLButtonElement>('[data-opening-toggle]');
const context = canvas?.getContext('2d');

// The words and the bars light up at once, whatever becomes of the picture.
endIntro();
hero?.classList.add('is-lit');
document.documentElement.classList.add('is-lit');

if (hero && canvas && context) {
  const reduced = window.matchMedia('(prefers-reduced-motion: reduce)');
  const lines = hero.dataset.opening === 'lines';
  const opening = lines ? new LinesOpening(canvas) : new GalaxyOpening();
  let isPaused = false;
  let isWindowOpen = false;
  let last = 0;
  let frame = 0;

  const runs = () => !reduced.matches && !isPaused && !isWindowOpen && opening.isSeen();

  const tick = (now: number) => {
    frame = 0;
    if (!runs()) {
      last = 0;
      return;
    }
    frame = requestAnimationFrame(tick);
    // At most sixty frames a second, also on a screen that shows twice as many.
    if (last && now - last < 15) return;
    // While no frame comes, as in another tab, nothing of it is missed.
    const seconds = last ? Math.min(0.05, (now - last) / 1000) : 0;
    last = now;
    opening.draw(context, seconds);
  };

  const go = () => {
    if (!frame && runs()) frame = requestAnimationFrame(tick);
  };

  const size = () => {
    const ratio = Math.min(2, window.devicePixelRatio || 1);
    const { clientWidth, clientHeight } = canvas;
    canvas.width = Math.round(clientWidth * ratio);
    canvas.height = Math.round(clientHeight * ratio);
    context.setTransform(ratio, 0, 0, ratio, 0, 0);
    opening.resize(clientWidth, clientHeight);
  };

  size();
  if (reduced.matches || window.scrollY > 40) opening.settle();
  if (reduced.matches) opening.draw(context, 0);
  go();

  window.addEventListener('resize', () => {
    size();
    opening.draw(context, 0);
  });
  window.addEventListener('scroll', go, { passive: true });
  reduced.addEventListener('change', () => {
    if (reduced.matches) {
      opening.settle();
      opening.draw(context, 0);
    }
    label();
    go();
  });

  const point = (event: PointerEvent) => opening.point({ x: event.clientX, y: event.clientY });
  window.addEventListener('pointermove', point, { passive: true });
  window.addEventListener('pointerdown', point, { passive: true });
  document.documentElement.addEventListener('pointerleave', () => opening.point(null));
  if (opening instanceof GalaxyOpening) {
    const button = hero.querySelector<HTMLElement>('.hero__download');
    button?.addEventListener('pointerenter', () => (opening.isOnButton = true));
    button?.addEventListener('pointerleave', () => (opening.isOnButton = false));
  }

  // Behind the open window there is nothing to see.
  document.addEventListener('vx:open', () => {
    isWindowOpen = true;
    hero.classList.add('is-behind');
  });
  document.addEventListener('vx:close', () => {
    isWindowOpen = false;
    hero.classList.remove('is-behind');
    go();
  });

  const label = () => {
    if (!toggle) return;
    toggle.hidden = reduced.matches;
    toggle.classList.toggle('is-paused', isPaused);
    toggle.title = (isPaused ? toggle.dataset.labelPlay : toggle.dataset.labelPause) ?? '';
    toggle.setAttribute('aria-label', toggle.title);
  };
  toggle?.addEventListener('click', () => {
    isPaused = !isPaused;
    label();
    go();
  });
  label();
}
