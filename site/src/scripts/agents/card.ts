// Brings a card at the notch to life (components/agents/Card.astro), as the app moves and answers it (Packages/Shell/Sources/
// Cards): the black drops out of the closed notch and the words follow row by row; an answer lights up, stays alone for a
// moment and goes home with the black. Every card and every word of it is on the page already: this only shows them.
import { sidesAt } from '../../lib/notch-card';
import { SpringGroup, type Spring } from '../spring';
import { LiveEyes } from './eyes';
import { reduced } from './calm';

/** CardMotion's: out of the notch a little too far, home as soon as the rows have gone, and from one card to the next. */
const springs = {
  drop: { response: 0.28, damping: 0.76 },
  home: { response: 0.26, damping: 1 },
  turn: { response: 0.3, damping: 0.9 },
} satisfies Record<string, Spring>;

/** How long the answer just given stays alone before the card goes home, in milliseconds. */
const joy = 180;

/** What an answer is: `hide` puts the card away, `open` leads to the chat, `write` is the visitor's own words, anything else is
 * the id of a button or a row. */
export interface Answer {
  /** The card's name on the page. */
  card: string;
  id: string;
  /** What the page says of it, if it says anything. */
  says: string | undefined;
}

export class LiveCard {
  onAnswer: (answer: Answer) => void = () => {};
  /** The card is out, or on its way. */
  isOut = true;
  private page: HTMLElement;
  private readonly pages: HTMLElement[];
  private readonly black: HTMLElement;
  private readonly eyes = new Map<Element, LiveEyes>();
  /** The black: how far it is out, in thousandths, and by how many pixels it is still higher than its card. */
  private readonly outline: SpringGroup<'out' | 'more'>;
  /** The card that goes home with its answer, how high it is, and the notch above it. */
  private going: { page: HTMLElement; full: number; notch: number } | null = null;
  private timer = 0;

  constructor(readonly root: HTMLElement) {
    const black = root.querySelector<HTMLElement>('[data-black]');
    this.pages = [...root.querySelectorAll<HTMLElement>('[data-page]')];
    const first = this.pages[0];
    if (!black || !first) throw new Error('The card is empty');
    this.black = black;
    this.page = first;
    for (const eyes of root.querySelectorAll<SVGSVGElement>('[data-eyes]')) this.eyes.set(eyes, new LiveEyes(eyes));
    this.outline = new SpringGroup({ out: 1000, more: 0 }, (values) => this.draw(values));
    root.addEventListener('click', (event) => this.click(event));
    root.addEventListener('keydown', (event) => this.key(event));
    for (const box of root.querySelectorAll<HTMLElement>('[data-box="long"]')) {
      box.addEventListener('scroll', () => this.read(), { passive: true });
      keepOutOfTheWay(box);
    }
    for (const row of root.querySelectorAll<HTMLElement>('[data-sample]')) {
      for (const type of ['pointerenter', 'focus']) row.addEventListener(type, () => this.point(row));
    }
    for (const words of root.querySelectorAll<HTMLTextAreaElement>('[data-words]')) {
      words.addEventListener('input', () => this.typed());
      // What the page has written there makes room for his own.
      words.addEventListener('focus', () => {
        if (!words.value || words.value !== words.dataset.draft?.slice(0, words.value.length)) return;
        words.value = '';
        this.typed();
      });
    }
  }

  /** The card in sight, by its name. */
  get name(): string {
    return this.page.dataset.page ?? '';
  }

  /** At home in the notch, at once: it hasn't come out yet. The keyboard and a screen reader reach it all the same, and
   * `onReach` brings it out for them; without that nobody does before it comes. */
  home(onReach?: () => void): void {
    this.isOut = false;
    this.root.classList.add('is-still');
    this.page.classList.remove('is-in');
    if (onReach) this.root.addEventListener('focusin', () => !this.isOut && !this.page.inert && onReach(), { once: true });
    else this.page.inert = true;
    this.outline.set({ out: 0, more: 0 });
    for (const eyes of this.eyes.values()) if (eyes.isOut) eyes.play('sink');
    // Two frames later that is drawn, and it may move.
    requestAnimationFrame(() => requestAnimationFrame(() => this.root.classList.remove('is-still')));
  }

  /** The card `name` comes out of the notch, or takes the place of the one that is out. */
  show(name: string = this.name): void {
    const next = this.pages.find(({ dataset }) => dataset.page === name);
    if (!next || (this.isOut && next === this.page)) return;
    window.clearTimeout(this.timer);
    const old = this.page;
    const before = old.offsetHeight;
    if (next !== old) this.keepFocus(old);
    this.letGo();
    if (this.isOut) {
      old.classList.add('is-leaving');
      old.classList.remove('is-in');
      old.inert = true;
      this.eyesOn(old)?.play('sink');
      window.setTimeout(() => this.page !== old && this.putAway(old), 400);
    } else if (next !== old) this.putAway(old);

    this.page = next;
    next.hidden = false;
    this.reset(next);
    this.root.classList.toggle('nc--line', 'line' in next.dataset);
    void next.offsetWidth;
    next.classList.add('is-in');
    const { out } = this.outline.values;
    this.outline.set({ out, more: this.isOut ? before - next.offsetHeight : 0 });
    this.move({ out: 1000, more: 0 }, this.isOut ? springs.turn : springs.drop);
    this.isOut = true;
    this.eyesOn(next)?.play('climb');
  }

  /** The visitor's answer, or the page's own for him: the button or the row lights up, and the card goes home with it. */
  answer(id: string): void {
    const pressed = this.page.querySelector<HTMLElement>(`[data-answer="${id}"]`);
    if (!this.isOut || !pressed) return;
    // His own words go with what he has ticked; Hide and the way to the chat send nothing.
    const own = id === 'write' ? (this.field()?.words.value.trim() ?? '') : '';
    const words = own || pressed.dataset.kind === 'main' ? [...this.ticked(), own].filter(Boolean).join(', ') : '';
    const says = words ? this.root.dataset.gets?.replace('%', words) : pressed.dataset.says;
    const answer = { card: this.name, id, says };
    this.leave(id === 'write' ? (this.field()?.input ?? null) : id === 'hide' || 'line' in this.page.dataset ? null : pressed);
    this.onAnswer(answer);
  }

  /** "Other…" puts a line in the place of the answers, to write in; `focus` is off when the page writes there itself. */
  write(is: boolean, { focus = true } = {}): void {
    const field = this.field();
    const answers = this.page.querySelector<HTMLElement>('[data-answers]');
    if (!field || !answers) return;
    const before = this.page.offsetHeight;
    answers.hidden = is;
    field.place.hidden = !is;
    this.outline.set({ out: this.outline.values.out, more: before - this.page.offsetHeight });
    this.move({ out: 1000, more: 0 }, springs.turn);
    this.eyesOn(this.page)?.play('climb');
    if (is) this.typed();
    else field.words.value = '';
    if (focus) (is ? field.words : answers.querySelector<HTMLElement>('[data-kind="write"]'))?.focus({ preventScroll: true });
  }

  /** The command or the change on the card, where it is longer than its box. */
  get box(): HTMLElement | null {
    return this.page.querySelector<HTMLElement>('[data-box="long"]');
  }

  rows(selector: string): HTMLElement[] {
    return [...this.page.querySelectorAll<HTMLElement>(`.nc__option${selector}`)];
  }

  /** Of a question that takes several answers: once one is ticked, they can be sent. */
  tick(row: HTMLElement, is: boolean): void {
    row.setAttribute('aria-checked', String(is));
    this.wake(this.page.querySelector('[aria-checked="true"]') !== null);
  }

  /** The frame under the rows shows what Claude has drawn of this one. */
  point(row: HTMLElement): void {
    for (const other of this.page.querySelectorAll('[data-sample]')) other.classList.toggle('is-shown', other === row);
    const shows = this.page.querySelector('[data-shows]');
    if (shows) shows.textContent = row.dataset.sample ?? '';
  }

  /** The line to write in, on a card that has one. */
  field(): { place: HTMLElement; input: HTMLElement; words: HTMLTextAreaElement; isOpen: boolean } | null {
    const place = this.page.querySelector<HTMLElement>('[data-field]');
    const words = place?.querySelector<HTMLTextAreaElement>('[data-words]');
    if (!place || !words?.parentElement) return null;
    return {
      place,
      input: words.parentElement,
      words,
      get isOpen() {
        return !place.hidden;
      },
    };
  }

  /** After every letter: the line grows with the words, and the one who waits reads along. */
  typed(): void {
    const field = this.field();
    if (!field) return;
    const { place, input, words } = field;
    words.style.height = 'auto';
    words.style.height = `${words.scrollHeight}px`;
    const send = place.querySelector<HTMLButtonElement>('[data-send]');
    if (send) send.disabled = !words.value.trim();
    // About where the next letter goes.
    const { left, top, height } = input.getBoundingClientRect();
    const letter = height / 5.6;
    this.eyesOn(this.page)?.lookAt({ x: left + (4 + (words.selectionEnd % 52)) * letter, y: top + height / 2 });
  }

  // MARK: What the visitor does

  private click(event: MouseEvent): void {
    const at = (name: string) => (event.target as Element).closest<HTMLElement>(`[data-${name}]`);
    if (at('back')) return this.write(false);
    if (at('send')) return this.answer('write');
    const pressed = at('answer');
    if (!pressed) return;
    if (pressed.dataset.kind === 'write') return this.write(true);
    if (pressed.dataset.opens) return this.show(pressed.dataset.opens);
    if (pressed.getAttribute('role') !== 'checkbox') return this.answer(pressed.dataset.answer ?? '');
    this.tick(pressed, pressed.getAttribute('aria-checked') !== 'true');
  }

  private key(event: KeyboardEvent): void {
    if (!(event.target instanceof HTMLTextAreaElement)) return;
    if (event.key === 'Enter' && !event.shiftKey && !event.altKey && !event.isComposing) {
      event.preventDefault();
      if (event.target.value.trim()) this.answer('write');
    } else if (event.key === 'Escape') {
      event.preventDefault();
      this.write(false);
    }
  }

  /** All that is asked was in sight once its end was: only then the main answer can be pressed. */
  private read(): void {
    const { box } = this;
    if (!box) return;
    const isAtEnd = box.scrollTop + box.clientHeight >= box.scrollHeight - 2;
    box.classList.toggle('is-long', !isAtEnd);
    if (isAtEnd) this.wake(true);
  }

  private wake(is: boolean): void {
    const main = this.page.querySelector<HTMLButtonElement>('[data-kind="main"]');
    if (main) main.disabled = !is;
  }

  private ticked(): string[] {
    return [...this.page.querySelectorAll('[aria-checked="true"] b')].map((title) => title.textContent ?? '');
  }

  // MARK: How it moves

  private leave(answer: HTMLElement | null): void {
    if (!this.isOut) return;
    const { page } = this;
    this.isOut = false;
    this.keepFocus(page);
    page.inert = true;
    const eyes = this.eyesOn(page);
    if (answer) {
      answer.classList.add('is-taken');
      page.classList.add('is-answered');
      const notch = parseFloat(getComputedStyle(page).paddingTop);
      if (!reduced.matches) this.going = { page, full: page.offsetHeight, notch };
      if (eyes) {
        const [from, card] = [eyes.root.getBoundingClientRect(), this.root.getBoundingClientRect()];
        eyes.home = { x: card.left + card.width / 2 - (from.left + from.width / 2), y: card.top + notch / 2 - (from.top + from.height * 0.917) };
      }
    }
    page.classList.remove('is-in');
    eyes?.play(answer ? 'leave' : 'sink');
    this.timer = window.setTimeout(() => this.move({ out: 0, more: 0 }, springs.home), answer ? joy : 50);
  }

  /** The keyboard stays where the card was: the next one's buttons come right after it. */
  private keepFocus(page: HTMLElement): void {
    if (!page.contains(document.activeElement)) return;
    this.root.tabIndex = -1;
    this.root.focus({ preventScroll: true });
  }

  /** The black moves on a spring, or is there at once. */
  private move(to: { out: number; more: number }, spring: Spring): void {
    if (reduced.matches) this.outline.set(to);
    else void this.outline.to(to, spring);
  }

  private draw({ out, more }: { out: number; more: number }): void {
    const progress = out / 1000;
    this.black.style.setProperty('--p', progress.toFixed(4));
    this.black.style.setProperty('--sides', sidesAt(progress).toFixed(4));
    this.black.style.setProperty('--more', `${more.toFixed(1)}px`);
    // The answer just given goes home in proportion to the black.
    if (this.going) {
      const { page, full, notch } = this.going;
      page.style.transform = `scale(${((notch + (full - notch) * Math.max(progress, 0)) / full).toFixed(4)})`;
    }
    this.root.classList.toggle('is-home', progress < 0.004 && !this.isOut);
  }

  private letGo(): void {
    if (this.going) this.going.page.style.transform = '';
    this.going = null;
  }

  private putAway(page: HTMLElement): void {
    page.hidden = true;
    page.classList.remove('is-leaving', 'is-in', 'is-answered');
  }

  /** As it was on the page: nothing read, ticked or written. */
  private reset(page: HTMLElement): void {
    page.inert = false;
    page.classList.remove('is-leaving', 'is-answered');
    for (const taken of page.querySelectorAll('.is-taken')) taken.classList.remove('is-taken');
    for (const row of page.querySelectorAll<HTMLElement>('[role="checkbox"]')) row.setAttribute('aria-checked', String('on' in row.dataset));
    const answers = page.querySelector<HTMLElement>('[data-answers]');
    const field = this.field();
    if (answers) answers.hidden = false;
    if (field) {
      field.place.hidden = true;
      field.words.value = '';
    }
    const box = page.querySelector<HTMLElement>('[data-box="long"]');
    if (box) {
      box.scrollTop = 0;
      box.classList.add('is-long');
      this.wake(false);
    }
    const sample = page.querySelector<HTMLElement>('[data-sample]');
    if (sample) this.point(sample);
  }

  /** The one who waits stands on the white button or, while the visitor writes, on his line. */
  private eyesOn(page: HTMLElement): LiveEyes | undefined {
    const field = page.querySelector('[data-field]:not([hidden]) [data-eyes]');
    const own = field ?? page.querySelector('[data-answers] [data-eyes]');
    return own ? this.eyes.get(own) : undefined;
  }
}

/** A long command lies in the way of whoever scrolls past it: it takes the wheel only once the pointer has moved over it since
 * the page last scrolled, and a finger once it was tapped. The keyboard has it as soon as it is there. */
function keepOutOfTheWay(box: HTMLElement): void {
  const rest = () => box.classList.toggle('is-resting', !box.matches(':focus-visible'));
  const wake = () => box.classList.remove('is-resting');
  rest();
  window.addEventListener('scroll', rest, { passive: true });
  box.addEventListener('pointermove', (event) => event.pointerType === 'mouse' && (event.movementX || event.movementY) && wake());
  box.addEventListener('click', wake);
  box.addEventListener('focus', wake);
}
