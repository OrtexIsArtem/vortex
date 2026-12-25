// The limits on Claude Code's page (components/agents/News.astro): as they come into view their bars run up, once. As the first
// one passes its tick, the page's own notch says so for as long as the app's does, and then keeps the small mark as long as
// the limits are in sight.
import { mayMove, onSight, reduced, wait } from './calm';
import { LiveCard } from './card';

/** The app's: a line on a limit stays for six seconds. */
const staysFor = 6000;

const meters = document.querySelector<HTMLElement>('[data-meters]');
const speaks = document.querySelector<HTMLElement>('[data-speaks]');
const root = speaks?.querySelector<HTMLElement>('[data-nc]');
const mark = speaks?.querySelector<HTMLElement>('.speaks__mark');

if (meters && speaks && root && mark && !reduced.matches && meters.getBoundingClientRect().top > window.innerHeight) {
  let isSeen = false;
  let hasSpoken = false;
  meters.classList.add('is-waiting');
  speaks.hidden = false;
  const line = new LiveCard(root);
  line.home();

  const speak = async (): Promise<void> => {
    await wait(420);
    meters.classList.remove('is-running');
    if (!isSeen || !mayMove()) return;
    hasSpoken = true;
    line.show();
    await wait(staysFor);
    line.fold();
    if (isSeen) mark.classList.add('is-on');
  };

  onSight(
    meters,
    (is) => {
      isSeen = is;
      if (!is) {
        line.fold();
        mark.classList.remove('is-on');
      } else if (meters.classList.contains('is-waiting')) {
        meters.classList.replace('is-waiting', 'is-running');
        void speak();
      } else if (hasSpoken && !line.isOut) mark.classList.add('is-on');
    },
    { rootMargin: '0px 0px -30% 0px' },
  );
}
