// The cards that hang on Claude Code's page (components/agents/Hang.astro): each comes out of its notch as the visitor comes to it,
// and plays once what one does with it; then it stays as that has left it, and is his to answer (card.ts). With Reduce Motion
// they are out from the start, as they were drawn.
import { nextFrame, onSight, reduced, wait } from './calm';
import { LiveCard } from './card';

/** What a card plays; `goes` says whether it still may: it stops as soon as the visitor is at the card himself. */
const plays: Record<string, (card: LiveCard, goes: () => boolean) => Promise<void>> = {
  /** The command goes by to its last line, and Allow wakes. */
  async read(card, goes) {
    const { box } = card;
    if (!box) return;
    const start = performance.now();
    for (let part = 0; part < 1 && goes(); ) {
      const now = await nextFrame();
      part = Math.min(Math.max(now - start, 0) / 1600, 1);
      box.scrollTop = (box.scrollHeight - box.clientHeight) * (part < 0.5 ? 2 * part * part : 1 - 2 * (1 - part) * (1 - part));
    }
  },
  /** Two answers are ticked, and words of one's own go with them. */
  async pick(card, goes) {
    for (const row of card.rows('[data-on]')) {
      if (!goes()) return;
      card.tick(row, true);
      await wait(420);
    }
    await wait(280);
    if (!goes()) return;
    card.write(true, { focus: false });
    await wait(420);
    const words = card.field()?.words;
    const draft = words?.dataset.draft ?? '';
    for (let length = 1; words && length <= draft.length && goes(); length++) {
      words.value = draft.slice(0, length);
      card.typed();
      await wait(32 + Math.random() * 44);
    }
    // Stopped halfway, the words are all there at once, unless he writes there himself.
    if (words?.value && !goes() && document.activeElement !== words) {
      words.value = draft;
      card.typed();
    }
  },
  /** One drawing after another. */
  async look(card, goes) {
    for (const row of card.rows('[data-sample]').slice(1)) {
      if (!goes()) return;
      card.point(row);
      await wait(1000);
    }
  },
};

/** From here on the two cards of a row stand beside each other (components/agents/Pair.astro). */
const beside = window.matchMedia('(min-width: 900px)');

for (const hang of document.querySelectorAll<HTMLElement>('[data-hang]')) {
  const root = hang.querySelector<HTMLElement>('[data-nc]');
  if (!root) continue;
  const card = new LiveCard(root);
  const play = plays[hang.dataset.plays ?? ''];
  const turn = () => (beside.matches ? Number(hang.dataset.turn) : 0);
  let isHis = false;
  let hasPlayed = false;
  /** He is at the card himself: a wheel or a finger that only takes the page past it isn't that, but pointing at a row is. */
  const his = (event: Event): void => {
    const [at, { type, pointerType, movementX, movementY }] = [event.target as Element, event as PointerEvent];
    if (type === 'pointerdown' && pointerType !== 'mouse') return;
    if (type === 'wheel' && !at.closest('[data-box="long"]:not(.is-resting)')) return;
    if (type === 'pointermove' && !(pointerType === 'mouse' && (movementX || movementY) && at.closest('[data-sample]'))) return;
    isHis = true;
  };
  for (const type of ['pointerdown', 'pointermove', 'click', 'wheel', 'keydown', 'focusin']) root.addEventListener(type, his, { passive: true });

  const come = async (): Promise<void> => {
    if (!card.isOut) card.show();
    if (!play || hasPlayed || isHis || reduced.matches) return;
    hasPlayed = true;
    for (const row of card.rows('[data-on]')) card.tick(row, false);
    // Its rows are there by then; the second card of a row waits for the first one to be through.
    await wait(1000 + turn() * 1500);
    const goes = () => !isHis && card.isOut && !reduced.matches;
    if (goes()) await play(card, goes);
  };

  if (reduced.matches) continue;
  // What the visitor has in front of him as the script comes stays there, and plays all the same.
  if (hang.getBoundingClientRect().top >= window.innerHeight) card.home(() => void come());
  onSight(
    hang,
    (is, observer) => {
      if (!is) return;
      observer.disconnect();
      window.setTimeout(come, turn() * 160);
    },
    { rootMargin: '0px 0px -27% 0px' },
  );
}
