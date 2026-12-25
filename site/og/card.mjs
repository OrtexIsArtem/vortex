// The social preview, 1200 × 630: the landing's first screen, as large as a thumbnail in a chat needs. The galaxy hangs from
// the notch, both drawn with the page's own code at the moment the page stands still at, so every render gives the same
// picture; under it the name and the tagline, in English for every language. Rendered to public/og.png by og/render.mjs.
import { en } from '../src/copy/en.ts';
import { hangingPath, metrics } from '../src/lib/shape.ts';
import { Galaxy, galaxy } from '../src/scripts/galaxy.ts';

/** So many pixels is one point of the galaxy, and so many higher it hangs than on the page: the room over it is for the spark. */
const scale = 1.42;
const lift = 48;
/** The notch, in the page's pixels. */
const notch = 1.55;

const art = new Galaxy();
const count = art.picture(galaxy.still, { x: 0, y: 0 }, 0, 600 / scale, metrics.notch.height);
const n = (value) => +value.toFixed(2);
const dots = Array.from({ length: count }, (_, i) => {
  // As dots.ts draws them: half a side and the light, and round where that half is below zero.
  const [x, y, half, light] = art.dots.subarray(4 * i, 4 * i + 4);
  const place = half < 0 ? `circle cx="${n(x)}" cy="${n(y)}" r="${n(-half)}"` : `rect x="${n(x - half)}" y="${n(y - half)}" width="${n(2 * half)}" height="${n(2 * half)}"`;
  return `<${place} opacity="${n(light)}"/>`;
});

const outline = { ...metrics.notch, radius: metrics.notchRadius, shoulder: 0 };

export default `<!doctype html>
<html lang="en">
  <head>
    <meta charset="utf-8" />
    <style>
      body {
        position: relative;
        width: 1200px;
        height: 630px;
        margin: 0;
        overflow: hidden;
        background: radial-gradient(ellipse 760px 480px at 50% 0, rgb(255 255 255 / 0.055), transparent 100%) #0a0a0b;
        color: #f5f5f7;
        font-family: -apple-system, BlinkMacSystemFont, 'SF Pro Display', 'Helvetica Neue', sans-serif;
        text-align: center;
      }

      svg {
        position: absolute;
        inset: 0;
      }

      p {
        position: absolute;
        left: 0;
        width: 100%;
        margin: 0;
        line-height: 1;
        white-space: nowrap;
      }

      .wordmark {
        top: 390px;
        font-size: 138px;
        font-weight: 200;
        letter-spacing: -0.045em;
        text-indent: -0.04em;
      }

      .tagline {
        top: 533px;
        font-size: 54px;
        font-weight: 500;
        letter-spacing: -0.022em;
      }
    </style>
  </head>
  <body data-ready>
    <svg width="1200" height="630" viewBox="0 0 1200 630">
      <g transform="translate(600 ${-lift}) scale(${scale})" fill="#fff">${dots.join('')}</g>
      <g transform="translate(600 0) scale(${notch})">
        <path d="${hangingPath(outline)}"/>
        <path d="${hangingPath(outline, false)}" fill="none" stroke="#fff" stroke-opacity="0.3"/>
        <circle cy="${metrics.notch.height / 2}" r="3" fill="#0d111b"/>
      </g>
    </svg>
    <p class="wordmark">${en.hero.wordmark}</p>
    <p class="tagline">${en.hero.tagline}</p>
  </body>
</html>`;
