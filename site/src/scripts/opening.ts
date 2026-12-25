// The galaxy of the app's first page, between the notch and the word as the landing opens (components/Hero.astro). The words
// don't wait for it. It goes on by itself, so a button in the corner stops it; out of sight and behind the open window it
// stands still, and with Reduce Motion it is one still picture.
import { dotCanvas, type DotCanvas } from './dots';
import { Galaxy, galaxy, idleLook, lookAt, mostDots, wobble, type Look } from './galaxy';
import { setGulp } from './notch';

const clamp = (value: number, min: number, max: number) => Math.min(max, Math.max(min, value));

/** What it keeps from frame to frame: its own time, and where the eyes look, which comes after the pointer as on a spring. */
class Show {
  /** The button the pointer is on: the eyes look down at it. Over the main one they smile, as in the app, and over the star
   *  for GitHub they are hearts. */
  button: 'download' | 'star' | null = null;

  private readonly art: Galaxy;
  /** So many pixels of the page is one point of the app, and so much room there is on each side, in those points. */
  private scale = 1;
  private half = 0;
  /** How far down into the picture the notch reaches: a phone's is smaller, and the picture hangs a little lower there. */
  private notch = 0;
  private time = 0;
  private look: Look = { x: 0, y: 0 };
  private speed: Look = { x: 0, y: 0 };
  private glad = 0;
  private love = 0;
  private pointer: { x: number; y: number; since: number } | null = null;

  constructor(
    private readonly canvas: HTMLCanvasElement,
    private readonly dots: DotCanvas,
  ) {
    // A small picture is as dense with fewer stars.
    this.art = new Galaxy(Math.min(dots.share, clamp(0.2 + (0.8 * canvas.clientHeight) / galaxy.height, 0.6, 1)));
    this.resize();
  }

  get isSeen(): boolean {
    return window.scrollY < this.canvas.offsetTop + this.canvas.clientHeight;
  }

  /** Takes the size the page gives the canvas. */
  resize(): void {
    const { canvas } = this;
    const ratio = Math.min(2, window.devicePixelRatio || 1);
    const notchHeight = parseFloat(getComputedStyle(canvas).getPropertyValue('--notch-h'));
    canvas.width = Math.round(canvas.clientWidth * ratio);
    canvas.height = Math.round(canvas.clientHeight * ratio);
    this.scale = canvas.clientHeight / galaxy.height;
    this.half = canvas.clientWidth / 2 / this.scale;
    this.notch = (notchHeight - canvas.offsetTop) / this.scale;
    this.dots.resize(canvas.width, canvas.height, this.scale * ratio);
  }

  /** Puts it where it is whole: with Reduce Motion, or for one who comes back to the page's middle. */
  settle(): void {
    this.time = galaxy.still;
  }

  /** Where the pointer is on the screen, or null once it has left. */
  point(at: { x: number; y: number } | null): void {
    this.pointer = at && {
      x: (at.x - window.innerWidth / 2) / this.scale,
      y: (at.y + window.scrollY - this.canvas.offsetTop) / this.scale,
      since: this.time,
    };
  }

  /** Goes on by `seconds` and draws. */
  draw(seconds: number): void {
    this.time += seconds;
    // A pointer at rest is of no interest any more after a while.
    const { time, pointer, look, speed } = this;
    const target = this.button ? { x: 0, y: 1 } : pointer && time - pointer.since < 3 ? lookAt(pointer.x, pointer.y) : idleLook(time);
    for (const axis of ['x', 'y'] as const) {
      speed[axis] += ((target[axis] - look[axis]) * 190 - speed[axis] * 21) * seconds;
      look[axis] += speed[axis] * seconds;
    }
    this.glad += ((this.button === 'download' ? 1 : 0) - this.glad) * Math.min(1, 16 * seconds);
    this.love += ((this.button === 'star' ? 1 : 0) - this.love) * Math.min(1, 8 * seconds);
    // The notch gives as the spark leaves it.
    if (seconds > 0 && time < 1.5) setGulp(wobble(time) * Math.exp(-time));
    this.dots.draw(this.art.dots, this.art.picture(time, look, this.glad, this.half, this.notch, this.love));
  }
}

const hero = document.querySelector<HTMLElement>('[data-hero]');
const canvas = hero?.querySelector<HTMLCanvasElement>('[data-galaxy]');
const toggle = hero?.querySelector<HTMLButtonElement>('[data-galaxy-toggle]');
const dots = canvas && dotCanvas(canvas, mostDots);

if (hero && canvas && toggle && dots) {
  const show = new Show(canvas, dots);
  const reduced = window.matchMedia('(prefers-reduced-motion: reduce)');
  /** Kept as it was last heard: asked for in every frame, Chrome may never tell that it has changed. */
  let isStill = false;
  let isPaused = false;
  let isBehind = false;
  let last = 0;
  let frame = 0;

  const runs = () => !isStill && !isPaused && !isBehind && show.isSeen;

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
    show.draw(seconds);
  };

  const go = () => {
    if (!frame && runs()) frame = requestAnimationFrame(tick);
  };

  const label = () => {
    toggle.hidden = isStill;
    toggle.classList.toggle('is-paused', isPaused);
    toggle.title = (isPaused ? toggle.dataset.labelPlay : toggle.dataset.labelPause) ?? '';
    toggle.setAttribute('aria-label', toggle.title);
  };

  /** Moves, or stands still, as the visitor's system asks. */
  const start = () => {
    isStill = reduced.matches;
    if (isStill) {
      show.settle();
      show.draw(0);
    }
    label();
    go();
  };

  if (window.scrollY > 40) show.settle();
  start();
  reduced.addEventListener('change', start);

  toggle.addEventListener('click', () => {
    isPaused = !isPaused;
    label();
    go();
  });
  window.addEventListener('scroll', go, { passive: true });
  window.addEventListener('resize', () => {
    show.resize();
    show.draw(0);
  });

  // While it stands still nothing else would draw it again.
  canvas.addEventListener('webglcontextrestored', () => show.draw(0));

  const point = (event: PointerEvent) => show.point({ x: event.clientX, y: event.clientY });
  window.addEventListener('pointermove', point, { passive: true });
  window.addEventListener('pointerdown', point, { passive: true });
  document.documentElement.addEventListener('pointerleave', () => show.point(null));
  for (const name of ['download', 'star'] as const) {
    const button = hero.querySelector<HTMLElement>(`.hero__${name}`);
    button?.addEventListener('pointerenter', () => (show.button = name));
    button?.addEventListener('pointerleave', () => (show.button = null));
  }

  document.addEventListener('vx:open', () => {
    isBehind = true;
    hero.classList.add('is-behind');
  });
  document.addEventListener('vx:close', () => {
    isBehind = false;
    hero.classList.remove('is-behind');
    go();
  });
}
