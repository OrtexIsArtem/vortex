// Brings the one who waits to life (components/agents/Eyes.astro, lib/notch-eyes.ts): it climbs onto its edge, looks where the
// pointer is, and leaps home with an answer. Nothing of it runs by itself for long: it blinks while the visitor is moving.
import { gone, lengthOf, movement, pictureOf, poseAt, still, type EyesPose, type Look, type Mood, type Movement, type MovementName } from '../../lib/notch-eyes';
import { mayMove, onPointer, onSight, reduced, type Point } from './calm';

const f = (n: number) => n.toFixed(1);

export class LiveEyes {
  mood: Mood;
  /** It stands on its edge, or is on its way there. */
  isOut: boolean;
  /** The way from its edge to the notch: it leaps home there. */
  home: Point = { x: 0, y: 0 };
  private pose: EyesPose;
  private run: { moves: Movement; start: number } | null = null;
  private look: Look = { x: 0, y: 0 };
  private aim: Look = { x: 0, y: 0 };
  private frame = 0;
  private last = 0;
  private isSeen = false;
  private stirs = 0;
  private stirsAt = 0;
  private readonly head: SVGGElement;
  private readonly inks: SVGPathElement[];
  private readonly paws: SVGEllipseElement[];

  constructor(
    readonly root: SVGSVGElement,
    { isOut = true } = {},
  ) {
    const head = root.querySelector('g');
    if (!head) throw new Error('The eyes have no head');
    this.head = head;
    this.inks = [...root.querySelectorAll('path')];
    this.paws = [...root.querySelectorAll('ellipse')];
    this.mood = root.dataset.mood as Mood;
    this.isOut = isOut;
    this.pose = isOut ? still(this.mood) : gone;
    if (!isOut) this.draw();
    onPointer((point) => this.isSeen && this.lookAt(point));
    window.addEventListener('scroll', () => this.isSeen && this.stir(), { passive: true });
    onSight(root, (is) => (this.isSeen = is));
  }

  /** One movement at a time, `delay` seconds from now; one that interrupts another goes on from where it is. */
  play(name: MovementName, { delay = 0, mood = this.mood } = {}): void {
    this.mood = mood;
    this.isOut = name !== 'leave' && name !== 'sink';
    if (reduced.matches) {
      this.run = null;
      this.pose = this.isOut ? still(mood) : gone;
      this.draw();
      return;
    }
    this.stirsAt = performance.now() + 2600 + Math.random() * 1800;
    this.run = { moves: movement(name, mood, this.pose, delay), start: performance.now() };
    this.kick();
  }

  /** Looks at a point on the screen, more to the side the farther it is; ahead at none. */
  lookAt(point: Point | null): void {
    if (!this.isOut || this.mood === 'asleep' || !point || reduced.matches) this.aim = { x: 0, y: 0 };
    else {
      const { left, top, width, height } = this.root.getBoundingClientRect();
      const [x, y] = [point.x - (left + width / 2), point.y - (top + height * 0.77)];
      const far = Math.hypot(x, y) + 60;
      this.aim = { x: x / far, y: y / far };
    }
    this.kick();
    this.stir();
  }

  /** A blink, and every third time a look aside: a few seconds after the last one, and only as the visitor does something. */
  private stir(): void {
    const now = performance.now();
    if (now < this.stirsAt || this.run || !this.isOut || this.mood !== 'waiting' || !mayMove()) return;
    this.stirsAt = now + 4000 + Math.random() * 4000;
    this.stirs += 1;
    this.run = { moves: movement(this.stirs % 3 ? 'blink' : 'glance', this.mood, this.pose), start: now };
    this.kick();
  }

  private kick(): void {
    if (this.frame) return;
    this.last = performance.now();
    this.frame = requestAnimationFrame(this.tick);
  }

  private tick = (now: number): void => {
    const dt = Math.min((now - this.last) / 1000, 0.05);
    this.last = now;
    if (this.run) {
      const { moves, start } = this.run;
      const seconds = Math.max(0, now - start) / 1000;
      this.pose = poseAt(moves, seconds);
      if (seconds >= lengthOf(moves)) this.run = null;
    }
    const ease = 1 - Math.exp(-dt * 16);
    this.look = { x: this.look.x + (this.aim.x - this.look.x) * ease, y: this.look.y + (this.aim.y - this.look.y) * ease };
    const isTurning = Math.abs(this.aim.x - this.look.x) + Math.abs(this.aim.y - this.look.y) > 0.004;
    this.draw();
    this.frame = this.run || isTurning ? requestAnimationFrame(this.tick) : 0;
  };

  private draw(): void {
    const { head, eyes, paws, isSeen } = pictureOf(this.pose, this.look);
    this.head.setAttribute('transform', head);
    eyes.forEach(({ transform, d }, index) => {
      this.inks[index]?.setAttribute('transform', transform);
      this.inks[index]?.setAttribute('d', d);
    });
    paws.forEach((y, index) => {
      const paw = this.paws[index];
      if (!paw) return;
      paw.style.display = y === null ? 'none' : '';
      if (y !== null) paw.setAttribute('cy', String(y));
    });
    const { away } = this.pose;
    this.root.style.transform = away ? `translate(${f(this.home.x * away)}px, ${f(this.home.y * away)}px)` : '';
    this.root.style.visibility = isSeen || paws.some((y) => y !== null) ? '' : 'hidden';
  }
}
