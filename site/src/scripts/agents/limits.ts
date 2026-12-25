// The limits on Claude Code's page (components/agents/News.astro). The first one stands under its tick, and climbs past it once
// the numbers are in the upper half of the window. As it does, the page's own notch says so for as long as the app's would,
// and then keeps the small mark as long as the limits are in sight.
import { example, stays, thresholds } from '../../lib/agents-page';
import { mayMove, onSight, reduced, wait } from './calm';
import { LiveCard } from './card';

const meters = document.querySelector<HTMLElement>('[data-meters]');
const number = meters?.querySelector('[data-climbs]')?.firstChild;
const bar = meters?.querySelector<HTMLElement>('.meters__bar');
const tick = bar?.querySelector('.meters__tick');
const speaks = document.querySelector<HTMLElement>('[data-speaks]');
const root = speaks?.querySelector<HTMLElement>('[data-nc]');
const mark = speaks?.querySelector<HTMLElement>('[data-mark]');

/** Where the climb begins, and how long it takes, in milliseconds. */
const [from, climbs] = [example.fiveHours - 8, 1500];

if (meters && number && bar && tick && speaks && root && mark && !reduced.matches && meters.getBoundingClientRect().top > window.innerHeight) {
  let isSeen = false;
  let hasClimbed = false;
  let hasSpoken = false;
  speaks.hidden = false;
  const line = new LiveCard(root);
  line.home();

  const show = (percent: number): void => {
    number.textContent = String(Math.floor(percent));
    bar.style.setProperty('--value', String(percent / 100));
    tick.classList.toggle('is-passed', percent > thresholds.fiveHours);
  };
  show(from);

  const speak = async (): Promise<void> => {
    if (!isSeen || !mayMove()) return;
    hasSpoken = true;
    line.show();
    await wait(stays.limit * 1000);
    line.fold();
    if (isSeen) mark.classList.add('is-on');
  };

  const climb = (): void => {
    hasClimbed = true;
    if (!mayMove()) return show(example.fiveHours);
    const start = performance.now();
    let isPast = false;
    const step = (now: number): void => {
      const t = Math.min(1, Math.max(0, (now - start) / climbs));
      const percent = from + (example.fiveHours - from) * (1 - (1 - t) ** 2);
      show(percent);
      if (!isPast && percent > thresholds.fiveHours) {
        isPast = true;
        void speak();
      }
      if (t < 1) requestAnimationFrame(step);
    };
    requestAnimationFrame(step);
  };

  onSight(
    meters,
    (is) => {
      isSeen = is;
      if (!is) {
        line.fold();
        mark.classList.remove('is-on');
      } else if (!hasClimbed) climb();
      else if (hasSpoken && !line.isOut) mark.classList.add('is-on');
    },
    // Once the numbers are in the upper half the two lines above them have gone, and this one lies on neither.
    { rootMargin: '0px 0px -70% 0px' },
  );
}
