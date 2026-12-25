// The first screen of Claude Code's page (components/agents/Hero.astro): the card comes out of the page's own notch as the page
// opens. Answered, it goes home, and comes out once more.
import { reduced } from './calm';
import { LiveCard } from './card';

const hero = document.querySelector<HTMLElement>('[data-hero]');
const root = hero?.querySelector<HTMLElement>('[data-nc]');
if (!hero || !root) throw new Error('The first screen is missing from the page');

const card = new LiveCard(root);
card.onAnswer = () => window.setTimeout(() => card.show(), 1600);

if (!reduced.matches) {
  card.home();
  hero.classList.remove('is-coming');
  window.setTimeout(() => card.show(), 500);
}
