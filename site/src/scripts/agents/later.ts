// The one who waits, inside the huge notch on Claude Code's page (components/agents/Later.astro). A click on it brings a card
// out of the page's own notch, where it then stands on the white button; the answer, or Hide, sends it back. Left alone for a
// while it falls asleep, and wakes as the visitor moves: in the app it does so after two minutes.
import { mayMove, onPointer, onSight, reduced } from './calm';
import { LiveCard } from './card';
import { LiveEyes } from './eyes';

const later = document.querySelector<HTMLElement>('[data-later]');
const button = later?.querySelector<HTMLButtonElement>('[data-later-eyes]');
const drawn = button?.querySelector<SVGSVGElement>('[data-eyes]');
const called = later?.querySelector<HTMLElement>('[data-called]');
const root = called?.querySelector<HTMLElement>('[data-nc]');
if (!later || !button || !drawn || !called || !root) throw new Error('The huge notch is missing from the page');

const eyes = new LiveEyes(drawn);
called.hidden = false;
const card = new LiveCard(root);
card.home();
let sleep = 0;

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
  if (root.contains(document.activeElement)) button.focus({ preventScroll: true });
  window.setTimeout(() => {
    eyes.play('climb');
    rest();
  }, reduced.matches ? 0 : id === 'hide' ? 200 : 1600);
};

/** Awake, and asleep again once nothing has moved for a while. */
function rest(): void {
  window.clearTimeout(sleep);
  if (eyes.isOut && eyes.mood === 'asleep') eyes.play('wake', { mood: 'waiting' });
  sleep = window.setTimeout(() => eyes.isOut && mayMove() && eyes.play('doze', { mood: 'asleep' }), 9000);
}

let isSeen = false;
onSight(later, (is) => {
  isSeen = is;
  if (is) return rest();
  window.clearTimeout(sleep);
  // Its card doesn't follow the visitor to the other sections.
  if (!card.isOut) return;
  card.fold();
  eyes.play('climb');
});
onPointer(() => isSeen && rest());
window.addEventListener('scroll', () => isSeen && rest(), { passive: true });
