// Marks the link to the section in view in each list of a page's own sections ([data-spy]): a guide's, beside its text, and
// the menu bar's on a page that puts its sections there. Without scripts nothing is marked.
import { idOf, sectionAt, type Extent } from '../lib/section-spy';

const lists = [...document.querySelectorAll<HTMLElement>('[data-spy]')].map((list) => ({
  current: -1,
  entries: [...list.querySelectorAll<HTMLAnchorElement>('a[href^="#"]')].flatMap((link) => {
    const target = document.getElementById(idOf(link.hash));
    return target ? [{ link, target }] : [];
  }),
}));

/** A heading begins a section that lasts to the next one; a <section> has its own end. */
function extentOf(target: HTMLElement): Extent {
  const { top, bottom } = target.getBoundingClientRect();
  return target.tagName === 'SECTION' ? { top, bottom } : { top };
}

function mark(): void {
  // A section is in view once it has come up to here: below where a link to it lands.
  const line = Math.min(window.innerHeight * 0.3, 220);
  for (const list of lists) {
    const current = sectionAt(list.entries.map(({ target }) => extentOf(target)), line);
    if (current === list.current) continue;
    list.entries[list.current]?.link.removeAttribute('aria-current');
    list.entries[current]?.link.setAttribute('aria-current', 'true');
    list.current = current;
  }
}

let frame = 0;
const schedule = () => {
  frame ||= requestAnimationFrame(() => {
    frame = 0;
    mark();
  });
};
window.addEventListener('scroll', schedule, { passive: true });
window.addEventListener('resize', schedule);
mark();
