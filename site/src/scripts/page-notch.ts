// The notch in the menu bar of Ukraine's page: its ears open once the page is there, and then follow the day further down
// (components/ukraine/Light.astro), as the app's follow the schedule.
import { NotchEars } from './notch-ears';

const root = document.querySelector<HTMLElement>('[data-page-notch] [data-ears]');
if (!root) throw new Error('The notch is missing from the page');

const notch = new NotchEars(root);
window.setTimeout(() => notch.open(), 500);

/** The light on the page: when it comes, as «15:30», or null while it is on. */
export function setLight(until: string | null): void {
  notch.setLight(until);
}
