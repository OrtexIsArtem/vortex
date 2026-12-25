// The chat under the first screen's card, on a strip that moves as time goes (components/agents/Hero.astro): code where Claude
// works, and a bare line where it waits. What is new comes in at the strip's right end; what is written there while pages are
// built goes on from there. The browser moves it by itself, without a frame of this script's.
import { codeLines, endOfWork } from '../../lib/code-lines';

/** Pixels a second while Claude waits; while it works the strip runs faster, or it would show little but waiting. */
const speed = 66;
const faster = 3;
/** Enough for hours. */
const far = 1_000_000;
/** How much code is written ahead: more than one stretch of work ever takes. */
const ahead = 1600;
const rows = 12;

export class Tape {
  private readonly strip: HTMLElement;
  private readonly motion: Animation;
  /** Where the strip begins: so much of it is still to come in. */
  private readonly start: number;
  /** What is being written, or the wait that goes on: it ends once the other begins. */
  private last: HTMLElement;
  private seed = 101;

  constructor(private readonly root: HTMLElement) {
    const strip = root.querySelector<HTMLElement>('[data-strip]');
    const wait = strip?.querySelector<HTMLElement>('.tape__wait');
    if (!strip || !wait) throw new Error('The chat has no strip');
    this.strip = strip;
    this.start = parseFloat(getComputedStyle(strip).getPropertyValue('--waited')) + 40;
    this.last = wait;
    this.motion = strip.animate([{ transform: `translateX(${this.start}px)` }, { transform: `translateX(${this.start - far}px)` }], { duration: (far / speed) * 1000, fill: 'both' });
    this.motion.pause();
  }

  /** How long the work goes on that is there as the page opens, in milliseconds. */
  readonly lead = (40 / speed) * 1000;

  run(is: boolean): void {
    if (is) this.motion.play();
    else this.motion.pause();
  }

  /** Claude stops to ask: from here on the line is bare. */
  waits(): void {
    this.motion.updatePlaybackRate(1);
    this.begin('tape__wait', far, '<i class="dots"></i>');
  }

  /** It goes on. */
  works(): void {
    this.motion.updatePlaybackRate(faster);
    const { bright, plain, dim } = codeLines(this.seed++, ahead, rows);
    const code = `<svg class="code" style="width: ${ahead}px" viewBox="0 0 ${ahead} ${rows}" preserveAspectRatio="none"><path d="${bright}"/><path d="${plain}"/><path d="${dim}"/></svg>`;
    this.begin('tape__work', ahead, code);
  }

  /** The place on the strip that is at its right end now. */
  private get now(): number {
    return (Number(this.motion.currentTime ?? 0) / 1000) * speed - this.start;
  }

  private begin(kind: string, width: number, content: string): void {
    const { now } = this;
    // The wait that is on the page already goes on.
    if (kind === 'tape__wait' && this.last.classList.contains(kind)) {
      this.last.style.width = `${width}px`;
      return;
    }
    // What was written ends, and the next begins right there.
    const from = parseFloat(this.last.style.left);
    const long = Math.max(0, now - from);
    const wrote = this.last.classList.contains('tape__work') ? endOfWork(this.seed - 1, ahead, long) : long;
    this.last.style.width = `${wrote}px`;
    for (const part of [...this.strip.children] as HTMLElement[]) {
      if (parseFloat(part.style.left) + parseFloat(part.style.width) < now - this.root.clientWidth) part.remove();
    }
    const part = document.createElement('div');
    part.className = kind;
    part.style.left = `${from + wrote}px`;
    part.style.width = `${width}px`;
    part.innerHTML = content;
    this.strip.append(part);
    this.last = part;
  }
}
