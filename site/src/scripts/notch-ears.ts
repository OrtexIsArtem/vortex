// The notch with its ears on Ukraine's page (components/ukraine/NotchEars.astro): they grow out of the cutout and make room
// for what they say on the app's own spring, as the landing's notch does.
import { closedNotch, hangingPath, metrics, type Outline } from '../lib/shape';
import { SpringGroup, springs } from './spring';

const reduceMotion = matchMedia('(prefers-reduced-motion: reduce)');

function part<T extends Element>(root: Element, selector: string): T {
  const element = root.querySelector<T>(selector);
  if (!element) throw new Error(`The notch has no ${selector}`);
  return element;
}

export class NotchEars {
  private readonly row: HTMLElement;
  private readonly cutout: HTMLElement;
  private readonly until: HTMLElement;
  private readonly outline: SpringGroup<keyof Outline>;

  constructor(private readonly root: HTMLElement) {
    this.row = part(root, '.ears__row');
    this.cutout = part(root, '.ears__cutout');
    this.until = part(root, '[data-until]');
    const fill = part<SVGPathElement>(root, '.ears__fill');
    const edge = part<SVGPathElement>(root, '.ears__edge');
    this.outline = new SpringGroup<keyof Outline>(this.measure(), (values) => {
      fill.setAttribute('d', hangingPath(values));
      edge.setAttribute('d', hangingPath(values, false));
    });
    // The words keep to their ears when the notch changes its size with the page.
    window.addEventListener('resize', () => this.outline.set(this.measure()));
  }

  /** Puts the ears away at once, where motion is welcome, for `open` to grow them. */
  close(): void {
    if (reduceMotion.matches) return;
    this.root.classList.add('is-closed');
    this.outline.set(this.measure());
  }

  open(): void {
    if (!this.root.classList.contains('is-closed')) return;
    this.root.classList.remove('is-closed');
    this.settle();
  }

  /** Says when the light comes, as «15:30»; null while it is on. */
  setLight(until: string | null): void {
    this.root.classList.toggle('is-lit', until === null);
    if (until !== null) this.until.textContent = `до ${until}`;
    if (!this.root.classList.contains('is-closed')) this.settle();
  }

  private settle(): void {
    if (reduceMotion.matches) this.outline.set(this.measure());
    else void this.outline.to(this.measure(), springs.ears);
  }

  /** The outline around what the notch says now, in the app's points. */
  private measure(): Outline {
    const point = this.row.offsetHeight / metrics.notch.height || 1;
    const cutout = this.cutout.offsetWidth;
    const ear = this.root.classList.contains('is-closed') ? 0 : (this.row.offsetWidth - cutout) / 2;
    return closedNotch({ width: cutout / point, height: metrics.notch.height }, ear / point);
  }
}
