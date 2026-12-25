// The cards that hang on Claude Code's page (components/agents/Hang.astro): each comes out of its notch as it comes into view,
// can be answered, says what the chat gets, and comes out again. With Reduce Motion they are out from the start, as they were
// drawn.
import { onSight, reduced, wait } from './calm';
import { LiveCard } from './card';

for (const hang of document.querySelectorAll<HTMLElement>('[data-hang]')) {
  const root = hang.querySelector<HTMLElement>('[data-nc]');
  if (!root) continue;
  const card = new LiveCard(root);
  const first = card.name;
  const says = hang.querySelector<HTMLElement>('[data-says-here]');

  /** The page writes there itself, unless the visitor is at the card already. */
  const write = async (): Promise<void> => {
    await wait(1100);
    const field = card.field();
    if (!field || field.isOpen || !card.isOut || root.contains(document.activeElement)) return;
    card.write(true, { focus: false });
    const { words } = field;
    const draft = words.dataset.draft ?? '';
    await wait(500);
    for (let length = 1; length <= draft.length; length++) {
      if (document.activeElement === words || !card.isOut || !field.isOpen) return;
      words.value = draft.slice(0, length);
      card.typed();
      await wait(34 + Math.random() * 46 + (draft[length - 1] === '.' ? 260 : 0));
    }
  };

  const come = (): void => {
    if (card.isOut) return;
    says?.classList.remove('is-on');
    card.show(first);
    if ('writes' in hang.dataset && !reduced.matches) void write();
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
  card.home(come);
  onSight(
    hang,
    (is, observer) => {
      if (!is) return;
      observer.disconnect();
      come();
    },
    { rootMargin: '0px 0px -22% 0px' },
  );
}
