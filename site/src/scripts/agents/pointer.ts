// The drawn pointer that shows the click on the first screen, for whoever only looks.
import type { Point } from './calm';

export class DrawnPointer {
  private place: Point | null = null;
  private run: Animation | null = null;

  constructor(private readonly root: HTMLElement) {}

  /** From below and from the side, a little bent, as a hand moves it, to the lower right part of `target`. */
  async goTo(target: Element): Promise<void> {
    const [at, sky] = [target.getBoundingClientRect(), this.root.offsetParent?.getBoundingClientRect() ?? new DOMRect()];
    const to = { x: at.left - sky.left + at.width * 0.62, y: at.top - sky.top + at.height * 0.66 };
    const from = this.place ?? { x: Math.min(to.x + 190, sky.width - 30), y: to.y + 230 };
    const middle = { x: (from.x + to.x) / 2 + (from.y - to.y) * 0.16, y: (from.y + to.y) / 2 };
    this.place = to;
    this.root.classList.add('is-on');
    this.run?.cancel();
    this.run = this.root.animate(
      [from, middle, to].map(({ x, y }) => ({ transform: `translate(${x}px, ${y}px)` })),
      { duration: 900, easing: 'cubic-bezier(0.45, 0, 0.15, 1)', fill: 'forwards' },
    );
    await this.run.finished.catch(() => {});
  }

  press(is: boolean): void {
    this.root.classList.toggle('is-down', is);
  }

  leave(): void {
    this.root.classList.remove('is-on', 'is-down');
    this.place = null;
  }
}
