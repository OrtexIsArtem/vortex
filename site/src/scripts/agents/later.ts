// The one who waits, inside the huge notch on Claude Code's page (components/agents/Later.astro). A click on it brings a card
// out of the page's own notch, where it then stands on the white button. An answer ends the card, the way to the chat does, and
// so does Hide, as this one was called back from the notch: then nobody waits there any more, until the visitor plays it again
// or comes back to it. Left alone for a while the eyes fall asleep, and wake as he moves: in the app after two minutes.
import { mayMove, onPointer, onSight, reduced } from './calm';
import { LiveCard } from './card';
import { LiveEyes } from './eyes';

const later = document.querySelector<HTMLElement>('[data-later]');
const button = later?.querySelector<HTMLButtonElement>('[data-later-eyes]');
const drawn = button?.querySelector<SVGSVGElement>('[data-eyes]');
const called = later?.querySelector<HTMLElement>('[data-called]');
const root = called?.querySelector<HTMLElement>('[data-nc]');
const over = later?.querySelector<HTMLElement>('[data-later-over]');
const says = over?.querySelector<HTMLElement>('[data-later-says]');
const again = over?.querySelector<HTMLButtonElement>('[data-later-again]');
if (!later || !button || !drawn || !called || !root || !over || !says || !again) throw new Error('The huge notch is missing from the page');

const eyes = new LiveEyes(drawn);
called.hidden = false;
const card = new LiveCard(root);
card.home();
let sleep = 0;
let isSeen = false;

button.addEventListener('click', () => {
  if (card.isOut) return;
  window.clearTimeout(sleep);
  eyes.play('leave', { mood: 'waiting' });
  const isByKey = document.activeElement === button;
  window.setTimeout(
    () => {
      card.show();
      if (isByKey) root.querySelector<HTMLElement>('[data-kind="main"]')?.focus({ preventScroll: true });
    },
    reduced.matches ? 0 : 260,
  );
});

card.onAnswer = ({ id }) => {
  const isByKey = root.contains(document.activeElement);
  button.hidden = true;
  over.hidden = false;
  says.textContent = (id === 'hide' ? over.dataset.hidden : id === 'open' ? over.dataset.opened : over.dataset.answered) ?? '';
  if (isByKey) again.focus({ preventScroll: true });
};

/** The one who waits is back on its edge. */
function stand(): void {
  button!.hidden = false;
  over!.hidden = true;
  eyes.play('climb');
  if (isSeen) rest();
}

again.addEventListener('click', () => {
  const isByKey = document.activeElement === again;
  stand();
  if (isByKey) button.focus({ preventScroll: true });
});

/** Awake, and asleep again once nothing has moved for a while. */
function rest(): void {
  window.clearTimeout(sleep);
  if (eyes.isOut && eyes.mood === 'asleep') eyes.play('wake', { mood: 'waiting' });
  sleep = window.setTimeout(() => eyes.isOut && mayMove() && eyes.play('doze', { mood: 'asleep' }), 9000);
}

onSight(later, (is) => {
  isSeen = is;
  if (is) return rest();
  window.clearTimeout(sleep);
  // Its card doesn't follow the visitor to the other sections, and he finds the eyes there again.
  if (card.isOut) card.fold();
  else if (over.hidden) return;
  stand();
});
onPointer(() => isSeen && rest());
window.addEventListener('scroll', () => isSeen && rest(), { passive: true });
