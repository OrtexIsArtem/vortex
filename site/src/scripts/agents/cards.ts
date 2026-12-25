// The cards that hang on Claude Code's page (components/agents/Hang.astro): each comes out of its notch as the visitor comes to it,
// and plays once what one does with it; then it stays as that has left it. It can be answered: then it says what the chat gets,
// and comes out again. With Reduce Motion they are out from the start, as they were drawn.
import { nextFrame, onSight, reduced, wait } from './calm';
import { LiveCard } from './card';

/** What a card plays; `goes` says whether it still may: it stops as soon as the visitor is at the card himself. */
const plays: Record<string, (card: LiveCard, goes: () => boolean) => Promise<void>> = {
  /** The command goes by to its last line, and Allow wakes. */
  async read(card, goes) {
    const { box } = card;
    if (!box) return;
    const [way, start] = [box.scrollHeight - box.clientHeight, performance.now()];
    for (let part = 0; part < 1 && goes(); ) {
      const now = await nextFrame();
      part = Math.min(Math.max(now - start, 0) / 1600, 1);
      box.scrollTop = way * (part < 0.5 ? 2 * part * part : 1 - 2 * (1 - part) * (1 - part));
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

for (const hang of document.querySelectorAll<HTMLElement>('[data-hang]')) {
  const root = hang.querySelector<HTMLElement>('[data-nc]');
  if (!root) continue;
  const card = new LiveCard(root);
  const first = card.name;
  const says = hang.querySelector<HTMLElement>('[data-says-here]');
  const play = plays[hang.dataset.plays ?? ''];
  const turn = Number(hang.dataset.turn);
  let isHis = false;
  for (const type of ['pointerdown', 'wheel', 'keydown', 'focusin']) {
    root.addEventListener(type, () => (isHis = true), { passive: true });
  }

  const come = async (): Promise<void> => {
    if (card.isOut) return;
    says?.classList.remove('is-on');
    card.show(first);
    if (!play || reduced.matches) return;
    isHis = false;
    for (const row of card.rows('[data-on]')) card.tick(row, false);
    // Its rows are there by then; the second card of a row waits for the first one to be through.
    await wait(1000 + turn * 1500);
    const goes = () => !isHis && card.isOut;
    if (goes()) await play(card, goes);
  };

  card.onAnswer = ({ id, says: words }) => {
    if (says && words) {
      says.textContent = words;
      says.classList.add('is-on');
    }
    window.setTimeout(come, reduced.matches ? 1600 : id === 'hide' ? 1500 : 2300);
  };

  // What the visitor has in front of him as the script comes stays as it is.
  if (reduced.matches || hang.getBoundingClientRect().top < window.innerHeight) continue;
  card.home(() => void come());
  onSight(
    hang,
    (is, observer) => {
      if (!is) return;
      observer.disconnect();
      window.setTimeout(come, turn * 160);
    },
    { threshold: 0.5 },
  );
}
