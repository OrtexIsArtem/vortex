// The one who waits, in the huge notch on Claude Code's page (components/agents/Later.astro): it climbs onto its edge as the visitor
// comes there, and winks at a click.
import { onSight, reduced } from './calm';
import { LiveEyes } from './eyes';

const notch = document.querySelector<HTMLElement>('[data-later]');
const drawn = notch?.querySelector<SVGSVGElement>('[data-eyes]');
if (!notch || !drawn) throw new Error('The huge notch is missing from the page');

// What he has in front of him as the script comes stays as it is.
const isHere = reduced.matches || notch.getBoundingClientRect().top < window.innerHeight;
const eyes = new LiveEyes(drawn, { isOut: isHere });
if (!isHere) {
  onSight(
    drawn,
    (is, observer) => {
      if (!is) return;
      observer.disconnect();
      eyes.play('climb', 0.2);
    },
    { rootMargin: '0px 0px -30% 0px' },
  );
}
drawn.parentElement?.addEventListener('click', () => eyes.isOut && eyes.play('wink'));
