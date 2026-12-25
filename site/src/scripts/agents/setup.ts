// Connecting Claude Code, on the drawn Mac of Claude Code's page (components/agents/Setup.astro): the button adds the feature and
// takes it out again. As the Mac comes into view it is pressed once by itself, so whoever only scrolls sees the lines come.
import { mayMove, onSight, reduced, wait } from './calm';

const mac = document.querySelector<HTMLElement>('[data-mac]');
const button = mac?.querySelector<HTMLElement>('[data-add]');
const label = button?.querySelector<HTMLElement>('[data-label]');
const state = mac?.querySelector<HTMLElement>('[data-state]');
if (!mac || !button || !label || !state) throw new Error('The Mac is missing from the page');

let isConnected = true;
let turn = 0;

/** `isAtOnce`: nothing is told on the way. */
async function connect(is: boolean, isAtOnce = false): Promise<void> {
  const mine = ++turn;
  isConnected = is;
  label!.textContent = (is ? button!.dataset.remove : button!.dataset.addLabel) ?? '';
  mac!.classList.toggle('is-connected', is);
  mac!.classList.toggle('is-off', !is);
  mac!.classList.toggle('is-drawn', !isAtOnce);
  if (is && !isAtOnce && !reduced.matches) {
    state!.textContent = state!.dataset.connecting ?? '';
    await wait(980);
    if (mine !== turn) return;
  }
  state!.textContent = (is ? state!.dataset.connected : state!.dataset.off) ?? '';
}

button.addEventListener('click', () => void connect(!isConnected));

if (!reduced.matches && mac.getBoundingClientRect().top > window.innerHeight) {
  void connect(false, true);
  onSight(
    mac,
    async (is, observer) => {
      if (!is) return;
      observer.disconnect();
      const mine = turn;
      await wait(900);
      if (mine !== turn) return;
      if (mayMove()) {
        button.classList.add('is-pressed');
        await wait(160);
        button.classList.remove('is-pressed');
      }
      if (mine === turn) void connect(true);
    },
    { rootMargin: '0px 0px -45% 0px' },
  );
}
