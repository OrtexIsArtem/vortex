// The galaxy of the app's first page, with the same sums and the same numbers (WelcomeGalaxy.swift in
// Packages/Shell/Sources/Onboarding). A spark falls out of the notch and bursts into it, two eyes open in its heart, and all
// of it winds slowly in to them. What Vortex holds, a timer, a file and so on, flies in with it: at the line around the eyes
// each thing bursts, and its dots take the places in the eyes that have become empty by then.
//
// A picture is a function of the time, of where the eyes look and of how glad they are. The galaxy minds nobody, only the
// eyes follow the pointer. Everything is in the app's points: `x` is counted from the notch's middle, `y` from the top edge.

export interface Look {
  x: number;
  y: number;
}

export const galaxy = {
  /** How far down the picture reaches, and how wide it is at most. */
  height: 340,
  width: 620,
  /** The middle of the disc and of the eyes, and how far around it the line is. */
  middle: 170,
  line: 120,
  /** When the spark bursts. */
  burst: 0.55,
  /** A thing comes to the line every `gap` seconds, the first one at `first`; five are on their way at a time. */
  first: 4.3,
  gap: 4.4,
  /** So many seconds a dot goes along its arm from the line to its place in an eye, no faster than the stars. */
  inward: 5,
} as const;

const TAU = Math.PI * 2;

// ---- Numbers

const clamp = (x: number) => (x < 0 ? 0 : x > 1 ? 1 : x);
const mix = (a: number, b: number, part: number) => a + (b - a) * part;
/** 0 at `a` and before it, 1 at `b` and after it, and a smooth way between. */
const smooth = (a: number, b: number, x: number) => {
  const part = clamp((x - a) / (b - a));
  return part * part * (3 - 2 * part);
};
/** From 0 to 1, slower and slower. */
const slowing = (x: number) => 1 - Math.pow(1 - clamp(x), 3);
/** From 0 to 1 and a little over it, as on a spring. */
const springing = (seconds: number) =>
  seconds <= 0 ? 0 : 1 - Math.exp(-2.304 * seconds) * (Math.cos(3.498 * seconds) + 0.6586 * Math.sin(3.498 * seconds));
const fraction = (x: number) => x - Math.floor(x);
/** The same number from 0 to 1 for the same `n` on every run. */
const chance = (n: number) => fraction(Math.sin(n * 127.1 + 3.7) * 43758.5453);
/** From -1 to 1, mostly near 0. */
const bell = (n: number) => (chance(n) + chance(n + 0.31) + chance(n + 0.67)) / 1.5 - 1;
/** How the notch gives as the spark leaves it, `seconds` ago. */
export const wobble = (seconds: number) => (seconds < 0 ? 0 : Math.exp(-7 * seconds) * Math.sin(22 * seconds));

// ---- What it is made of

/** Stars run in along their arm, or by themselves between the two, and begin anew at the rim. */
const starCount = 4800;
const firstStar = 1400;
const eyeCount = 1400;
/** Dots of one thing: as many as there are places in the eyes for them. */
const thingDots = 155;

type Line = [number, number][];

const ring = (x: number, y: number, radius: number): Line =>
  Array.from({ length: 65 }, (_, i) => [x + radius * Math.cos((i / 64) * TAU), y + radius * Math.sin((i / 64) * TAU)]);

/** The things, each in parts with their share of its dots: a timer, a file, the clipboard, a task and a key. */
const outlines: [share: number, lines: Line[]][][] = [
  [
    [0.74, [ring(0, 1.5, 8.8), [[-2.6, -11], [2.6, -11]], [[0, -11], [0, -7.4]]]],
    [0.26, [[[0, 1.5], [0, -4.2]]]],
  ],
  [[1, [[[-7, -10], [2, -10], [7, -5], [7, 10], [-7, 10], [-7, -10]], [[2, -10], [2, -5], [7, -5]]]]],
  [
    [0.76, [[[-4, -8], [-7.5, -8], [-7.5, 10], [7.5, 10], [7.5, -8], [4, -8]], [[-4, -10.4], [4, -10.4], [4, -6.2], [-4, -6.2], [-4, -10.4]]]],
    [0.24, [[[-3.8, -1.4], [3.8, -1.4]], [[-3.8, 2.4], [3.8, 2.4]], [[-3.8, 6.2], [1.2, 6.2]]]],
  ],
  [
    [0.68, [ring(0, 0, 9.6)]],
    [0.32, [[[-4.4, 0.4], [-1.2, 3.8], [4.8, -3.6]]]],
  ],
  [[1, [ring(-5.4, 0, 4.9), [[-0.4, 0], [10, 0], [10, 4.4]], [[5.4, 0], [5.4, 3.6]]]]],
];

/** Dots all along a drawing, a little off its lines: x, y, x, y… */
function dotsAlong(parts: (typeof outlines)[number]): Float32Array {
  const dots: number[] = [];
  parts.forEach(([share, lines], part) => {
    const pieces = lines.flatMap((line) => line.slice(1).map((to, i) => ({ from: line[i]!, to, length: Math.hypot(to[0] - line[i]![0], to[1] - line[i]![1]) })));
    const whole = pieces.reduce((sum, piece) => sum + piece.length, 0);
    const count = Math.round(thingDots * share);
    let piece = 0;
    let behind = 0;
    for (let index = 0; index < count; index++) {
      const at = ((index + 0.5) / count) * whole;
      while (piece < pieces.length - 1 && behind + pieces[piece]!.length < at) behind += pieces[piece++]!.length;
      const { from, to, length } = pieces[piece]!;
      const along = clamp((at - behind) / length);
      const own = index + 200 * part;
      dots.push(mix(from[0], to[0], along) + chance(own + 3) - 0.5, mix(from[1], to[1], along) + chance(own + 5) - 0.5);
    }
  });
  return Float32Array.from(dots);
}

/** Places in an open eye, each as far from those before it as the best of eight tries: along the lids, and from the upper
 *  one down to the lower one. */
function eyePlaces(count: number): { along: Float32Array; down: Float32Array } {
  const along = new Float32Array(count);
  const down = new Float32Array(count);
  const xs = new Float32Array(count);
  const ys = new Float32Array(count);
  const five = new Float64Array(5);
  for (let number = 0; number < count; number++) {
    let best = -1;
    for (let attempt = 1; attempt <= 8; attempt++) {
      const n = 8 * number + attempt;
      // The middle one of five numbers, as an eye is widest in its middle.
      for (let i = 0; i < 5; i++) five[i] = chance(n * 7.13 + (i + 1) * 31.7);
      const u = five.sort()[2]!;
      const v = chance(n * 3.77 + 5);
      const x = 5.016 * (6 * u * u - 4 * u * u * u - 1);
      const y = 27.8 * u * (1 - u) * (2 * v - 1);
      let room = Infinity;
      for (let other = 0; other < number; other++) {
        const dx = xs[other]! - x;
        const dy = ys[other]! - y;
        const far = dx * dx + dy * dy;
        if (far < room) room = far;
      }
      if (room <= best) continue;
      best = room;
      along[number] = u;
      down[number] = v;
      xs[number] = x;
      ys[number] = y;
    }
  }
  return { along, down };
}

// ---- How it moves

/** A point of the disc as one sees it, from a little above and leaning to the left. `project` leaves it here: thousands of
 *  them in a frame, and none is kept. */
let spotX = 0;
let spotY = 0;
let spotDepth = 0;
let spotScale = 1;

function project(radius: number, angle: number, height = 0): void {
  const across = Math.cos(angle) * radius;
  const deep = Math.sin(angle) * radius;
  spotDepth = deep * 0.921 - height * 0.39;
  spotScale = 760 / (760 - spotDepth);
  const x = across * spotScale;
  const y = (deep * 0.39 - height * 0.921) * spotScale;
  spotX = x * 0.9916 + y * 0.1296;
  spotY = galaxy.middle - x * 0.1296 + y * 0.9916;
}

/** How far the galaxy has turned: fast at first. */
const turnAt = (time: number) => time * 0.17 + 3 * (1 - Math.exp((galaxy.burst - time) * 0.9));

const arrival = (thing: number) => galaxy.first + thing * galaxy.gap;

/** Which thing comes next. */
const nextAt = (time: number) => Math.max(0, Math.ceil((time - galaxy.first) / galaxy.gap));

/** Where on the line a thing arrives: on the near side, now on the left, now on the right. */
const landings = [0.787, -0.88, 0.905, -0.819, 1.173].map((angle) => Math.PI / 2 + angle);

/** Leaves in the spot where a thing is, and answers how much of its way is behind it. Its places and turns were searched
 *  for: no two things come near each other, nor any of them the eyes. */
function placeThing(thing: number, time: number): number {
  const gone = 1 - (arrival(thing) - time) / (5 * galaxy.gap);
  const way = clamp(gone);
  const angle = landings[thing % 5]! - 2.706 * (1 - way) - 0.729 * (1 - way * way * way);
  project(galaxy.line + 126 * (1 - Math.pow(way, 1.7)), angle, -14.6 * Math.sin(angle));
  return gone;
}

/** Where the eyes look while nobody moves the pointer. They see each thing off its last two seconds, look ahead once they
 *  have it, and glance up at those that are far yet. */
export function idleLook(time: number): Look {
  const next = nextAt(time);
  const last = next - 1;
  const since = time - arrival(last);
  const toward = (thing: number): Look => {
    placeThing(thing, time);
    return { x: clamp(spotX / 210 + 0.5) * 2 - 1, y: clamp((spotY - galaxy.middle) / 150 + 0.5) * 2 - 1 };
  };
  if (last >= 0 && since < 0.4) return toward(last);
  if (time > 2.7 && since > galaxy.gap - 2.1) return toward(next);
  return last >= 0 && since > 1.5 ? { x: last % 2 === 0 ? -0.6 : 0.6, y: -0.4 } : { x: 0, y: 0 };
}

/** Where the eyes look to see a pointer at `x`, `y`. */
export function lookAt(x: number, y: number): Look {
  const down = y - galaxy.middle;
  const far = Math.max(Math.hypot(x, down), 150);
  return { x: x / far, y: down / far };
}

const blink = (since: number) => (since < 0 ? 0 : since < 0.06 ? since / 0.06 : since < 0.11 ? 1 : 1 - clamp((since - 0.11) / 0.15));

/** So long after a thing has burst its `number`th dot is in its place. */
const landsAfter = (number: number) => 2.4 + 1.3 * chance(number + 19);

// ---- The drawing

/** The layers, from the back to the front: `loose` are the dots on their way to the eyes and from them. */
const back = 0;
const front = 1;
const loose = 2;
const eyes = 3;
/** Light in ten steps: a picture is a few dozen changes of ink, not thousands. */
const inks = Array.from({ length: 10 }, (_, step) => `rgba(255, 255, 255, ${(step + 1) / 10})`);

export class Galaxy {
  // The stars.
  private readonly stars: number;
  private readonly late: Float32Array;
  private readonly light: Float32Array;
  private readonly size: Float32Array;
  private readonly way: Float32Array;
  private readonly aside: Float32Array;
  private readonly height: Float32Array;

  // The dots of the eyes, and what of their places in them never changes.
  private readonly eyeCubic = new Float32Array(eyeCount);
  private readonly eyeSoft = new Float32Array(eyeCount);
  private readonly eyeBend = new Float32Array(eyeCount);
  private readonly eyeDown = new Float32Array(eyeCount);
  private readonly eyeThick = new Float32Array(eyeCount);
  private readonly eyeLate = new Float32Array(eyeCount);
  private readonly eyeLight = new Float32Array(eyeCount);
  private readonly eyeAside = new Float32Array(eyeCount);
  private readonly eyeLife = new Float32Array(eyeCount);

  private readonly things = outlines.map(dotsAlong);

  // The dots of the picture being drawn, and how many there are of each layer and light.
  private readonly xs: Float32Array;
  private readonly ys: Float32Array;
  private readonly sizes: Float32Array;
  private readonly keys: Uint8Array;
  private readonly order: Uint16Array;
  private readonly tally = new Uint16Array(41);
  private count = 0;

  /** `share`: how many of the app's stars there are, for a smaller picture. */
  constructor(share = 1) {
    const stars = (this.stars = Math.round(starCount * share));
    const own = (of: (i: number) => number) => Float32Array.from({ length: stars }, (_, index) => of(firstStar + index));
    this.late = own((i) => chance(i + 97));
    this.light = own((i) => 0.28 + 0.72 * chance(i + 53));
    this.size = own((i) => 0.5 + 0.55 * Math.pow(chance(i + 31), 2));
    this.way = own((i) => Math.pow(chance(i + 11), 0.9));
    this.aside = own((i) => bell(i + 7));
    this.height = own((i) => bell(i + 501));

    const places = eyePlaces(eyeCount / 2);
    for (let i = 0; i < eyeCount; i++) {
      const u = places.along[i >> 1]!;
      const rest = 1 - u;
      const bend = 3 * u * rest;
      this.eyeCubic[i] = u * u * u - rest * rest * rest;
      this.eyeSoft[i] = bend * (u - rest);
      this.eyeBend[i] = bend;
      this.eyeDown[i] = places.down[i >> 1]!;
      this.eyeThick[i] = chance(i + 29) - 0.5;
      this.eyeLate[i] = chance(i + 97);
      this.eyeLight[i] = 0.28 + 0.72 * chance(i + 53);
      this.eyeAside[i] = bell(i + 7);
      this.eyeLife[i] = 16 + 12 * chance(i + 211);
    }

    const most = stars + 2 * eyeCount + 5 * (thingDots + 5);
    this.xs = new Float32Array(most);
    this.ys = new Float32Array(most);
    this.sizes = new Float32Array(most);
    this.keys = new Uint8Array(most);
    this.order = new Uint16Array(most);
  }

  /**
   * Draws the picture at `time`, in the app's points around the notch's middle. `look`: from -1 to 1, to the right and down.
   * `glad`: from 0 to 1, how much the eyes smile. `half`: how much room there is on each side.
   */
  draw(context: CanvasRenderingContext2D, time: number, look: Look, glad: number, half: number): void {
    const age = time - galaxy.burst;
    if (age <= 0) {
      this.drawSpark(context, time);
      return;
    }
    const next = nextAt(time);
    const last = next - 1;
    const since = last >= 0 ? time - arrival(last) : Infinity;
    this.count = 0;
    this.tally.fill(0);
    this.addStars(time, age, next, since, half);
    this.addThings(time, next);
    this.addEyes(time, age, next, since, look, glad);
    this.sort();

    this.drawLayer(context, back);
    this.drawLine(context, time, last, since, back);
    this.drawLine(context, time, last, since, front);
    this.drawLayer(context, front);
    this.drawLayer(context, loose);
    this.drawLayer(context, eyes);

    // A ring goes out from the spark as it bursts, and a small one from each thing.
    if (age < 0.7) this.drawRing(context, 0, galaxy.middle, 330 * slowing(age / 0.7), 0.39, 0.7 * Math.pow(1 - age / 0.7, 2));
    if (since < 0.55) {
      placeThing(last, arrival(last));
      this.drawRing(context, spotX, spotY, 6 + 38 * slowing(since / 0.55), 0.7, 0.9 * Math.pow(1 - since / 0.55, 2));
    }
  }

  // ---- Dots by layer and light

  private dot(layer: number, x: number, y: number, size: number, light: number): void {
    const step = Math.round(clamp(light) * 10) - 1;
    if (step < 0) return;
    const at = this.count++;
    const key = layer * 10 + step;
    this.xs[at] = x;
    this.ys[at] = y;
    this.sizes[at] = size;
    this.keys[at] = key;
    this.tally[key + 1]!++;
  }

  /** Puts the dots in the order they are drawn in; `tally` then says where each layer's light begins. */
  private sort(): void {
    const { tally, keys, order, count } = this;
    for (let key = 1; key <= 40; key++) tally[key]! += tally[key - 1]!;
    const at = tally.slice();
    for (let i = 0; i < count; i++) order[at[keys[i]!]!++] = i;
  }

  private drawLayer(context: CanvasRenderingContext2D, layer: number): void {
    const { xs, ys, sizes, order, tally } = this;
    for (let step = 0; step < 10; step++) {
      const from = tally[layer * 10 + step]!;
      const to = tally[layer * 10 + step + 1]!;
      if (from === to) continue;
      context.fillStyle = inks[step]!;
      for (let i = from; i < to; i++) {
        const at = order[i]!;
        const size = sizes[at]!;
        context.fillRect(xs[at]! - size, ys[at]! - size, 2 * size, 2 * size);
      }
    }
  }

  // ---- The galaxy

  /** How much of the things is there: they gather out of dots. */
  private static born(time: number): number {
    return smooth(1.6, 2.5, time);
  }

  private addStars(time: number, age: number, next: number, since: number, half: number): void {
    // They keep off a thing, so that one can read it.
    const born = Galaxy.born(time);
    const shades: { x: number; y: number; scale: number; there: number }[] = [];
    for (let thing = next; thing < next + 5; thing++) {
      const there = smooth(0, 0.09, placeThing(thing, time)) * born;
      if (there > 0) shades.push({ x: spotX, y: spotY, scale: spotScale, there });
    }
    if (since < 0.5) {
      placeThing(next - 1, arrival(next - 1));
      shades.push({ x: spotX, y: spotY, scale: spotScale, there: (1 - smooth(0, 0.5, since)) * born });
    }

    const turn = turnAt(time);
    const flash = 0.5 * Math.exp(-3.4 * age);
    const spring = springing(age);
    const run = Math.max(0, age - 0.8);
    // The burst is over once every star has got to its place.
    const settled = age > 6;
    for (let i = 0; i < this.stars; i++) {
      const index = firstStar + i;
      const isLoner = index % 5 === 0;
      const late = this.late[i]!;
      const left = fraction(this.way[i]! - run / (isLoner ? 25 : 18));
      const out = settled ? 1 : mix(slowing(age / (0.9 + 0.7 * late)), spring, 0.35);
      const radius = isLoner ? 84 + 184 * left : 74 + 184 * Math.pow(left, 1.1);
      const angle = isLoner
        ? late * TAU + 1.4 * (1 - left) + turn * 0.8
        : (index % 2) * Math.PI - Math.log(radius / 74) * 2.5 + this.aside[i]! * (0.62 - 0.3 * left) + turn;
      project(radius * out, angle, this.height[i]! * mix(15, 4, left) * out);
      const near = clamp(0.5 + spotDepth / 420);
      const shine = 0.82 + 0.18 * Math.sin(time * (1.5 + 3 * late) + late * 40);
      let light = this.light[i]! * shine * mix(0.34, 1, near) * smooth(1, 0.9, left) * mix(0.12, 1, smooth(0, 0.16, left));
      light = light * (isLoner ? 0.55 : 1) + flash;
      for (const thing of shades) {
        const dx = spotX - thing.x;
        if (dx > 45 || dx < -45) continue;
        const far = Math.hypot(dx, spotY - thing.y) / thing.scale;
        if (far < 30) light *= 1 - 0.88 * thing.there * smooth(30, 17, far);
      }
      // By the screen's sides they fade, so those never cut the galaxy.
      const room = half - Math.abs(spotX);
      if (room < 34) light *= smooth(2, 34, room);
      const size = this.size[i]! * mix(0.62, 1.25, near) * spotScale * (isLoner ? 0.9 : 1);
      this.dot(spotDepth < 0 ? back : front, spotX, spotY, size, light);
    }
  }

  /** The line, and the light that runs round it from where a thing has burst: its far half behind the eyes, its near half
   *  before them. */
  private drawLine(context: CanvasRenderingContext2D, time: number, last: number, since: number, layer: number): void {
    const there = smooth(2.2, 3.2, time);
    if (there <= 0) return;
    context.lineWidth = 1.1;
    context.lineCap = 'round';
    project(galaxy.line, 0);
    let x = spotX;
    let y = spotY;
    for (let part = 1; part <= 72; part++) {
      const angle = (part / 72) * TAU;
      project(galaxy.line, angle);
      if (spotDepth < 0 === (layer === back)) {
        let light = mix(0.07, 0.2, 0.5 + 0.5 * Math.sin(angle));
        if (since < 2.2) {
          const far = Math.abs(((angle - landings[last % 5]! + 3 * Math.PI) % TAU) - Math.PI);
          light += 0.9 * (Math.exp(-5 * Math.pow(far - since * 2.1, 2)) * (1 - since / 2.2) + Math.exp(-9 * far * far - 4 * since));
        }
        const step = Math.round(clamp(light * there) * 10) - 1;
        if (step >= 0) {
          context.strokeStyle = inks[step]!;
          context.beginPath();
          context.moveTo(x, y);
          context.lineTo(spotX, spotY);
          context.stroke();
        }
      }
      x = spotX;
      y = spotY;
    }
  }

  private addThings(time: number, next: number): void {
    const born = Galaxy.born(time);
    for (let thing = next; thing < next + 5; thing++) {
      const gone = placeThing(thing, time);
      const there = smooth(0, 0.09, gone) * born;
      if (there <= 0.01) continue;
      // The nearer it comes, the brighter it is.
      const light = there * mix(0.5, 1, clamp(0.5 + spotDepth / 420)) * mix(0.85, 1, smooth(0.7, 1, gone));
      const size = mix(1.42, 1.62, smooth(0.6, 1, gone)) * spotScale;
      const apart = 34 * (1 - there);
      const layer = spotDepth < 0 ? back : front;
      const dots = this.things[thing % 5]!;
      for (let i = 0; i < dots.length; i += 2) {
        const angle = (i / 2) * 2.4;
        this.dot(layer, spotX + dots[i]! * size + Math.cos(angle) * apart, spotY + dots[i + 1]! * size + Math.sin(angle) * apart, 0.84, light);
      }
    }
  }

  // ---- The eyes

  private addEyes(time: number, age: number, next: number, since: number, look: Look, glad: number): void {
    const last = next - 1;
    // They light up as the dots of a thing reach them, wince as it bursts, and blink as they turn to the next one.
    const power = last >= 0 ? smooth(2.4, 3.4, since) * (1 - smooth(3.5, 4.4, since)) : 0;
    const shut = Math.max(blink(since - 0.03), blink(since - 2.28), glad);
    const stretch = 1 + 0.035 * power;

    // Between two lids, curved as the app's character has them. Shut, an eye is a line.
    const half = 3.8 + 0.8 * shut;
    const soft = half * (1 - 0.5 * shut);
    const line = 2.4 - 6.9 * glad;
    const upper = shut * (line + 8.2) - 8.2;
    const lower = shut * (line - 8.2) + 8.2;
    const apart = 6.4 + 0.7 * shut - 0.4 * Math.abs(look.x);

    const hungry = next === 0 ? 2.9 : arrival(last) + 1.6;
    const fed = arrival(next) - 0.5;
    const turn = turnAt(time);
    let hitX = 0;
    let hitY = 0;
    let hitScale = 1;
    if (last >= 0) {
      placeThing(last, arrival(last));
      hitX = spotX;
      hitY = spotY;
      hitScale = spotScale;
    }

    for (let i = 0; i < eyeCount; i++) {
      const late = this.eyeLate[i]!;
      const bend = this.eyeBend[i]!;
      const side = i % 2 === 0 ? -1 : 1;
      // The eye at the side they look to is farther away.
      const far = Math.max(0, look.x * side);
      const inX = (half * this.eyeCubic[i]! + soft * this.eyeSoft[i]!) * 1.32 * (1 - 0.16 * far);
      const inY = (bend * mix(upper, lower, this.eyeDown[i]!) * 1.13 + this.eyeThick[i]! * 3 * shut) * (1 - 0.05 * far);
      const x = (side * apart + inX + look.x * 2.8) * 4.6;
      const y = galaxy.middle + (inY + look.y * 2.3) * 4.6 * stretch;

      // Before a thing comes its places become empty, one after another, and wait for its dots: each thing fills every
      // ninth, not those of the one before it.
      const number = Math.floor(i / 9);
      if (last >= 0 && i % 9 === (2 * last) % 9 && since < landsAfter(number)) {
        this.addBurst(number, since, last, hitX, hitY, hitScale, x, y);
        continue;
      }
      if (i % 9 === (2 * next) % 9) {
        const went = time - mix(hungry, fed, late);
        if (went > 0) {
          this.addLeaving(x, y, went);
          continue;
        }
      }
      const gathered = smooth(1.35 + late * 0.5, 2.1 + late * 0.5, time);
      if (gathered < 1) {
        this.addGathering(time, age, late, this.eyeLight[i]!, x, y, gathered);
        continue;
      }
      this.dot(eyes, x, y, 1 + 0.1 * power, 0.62 + 0.38 * this.eyeLight[i]! + 0.3 * power);

      // In the others a new dot is there before the old one goes: it comes along the arm.
      if (time <= 2.9) continue;
      const life = this.eyeLife[i]!;
      const old = fraction(time / life + late) * life;
      const gone = 1 - (life - old) / galaxy.inward;
      if (gone > 0) {
        const radius = galaxy.line * mix(1, 0.38, gone);
        project(radius, (i % 2) * Math.PI - Math.log(radius / 74) * 2.5 + 0.55 * this.eyeAside[i]! + turn);
        const near = smooth(0.3, 1, gone);
        this.dot(loose, mix(spotX, x, near), mix(spotY, y, near), 0.85, smooth(0, 0.2, gone) * mix(0.35, 0.95, gone) * smooth(2.9, 4.6, time));
      } else if (time - old > 3.2) {
        this.addLeaving(x, y, old);
      }
    }
  }

  /** A dot that has done its time: the whirl takes it along, and it fades. */
  private addLeaving(x: number, y: number, seconds: number): void {
    const gone = seconds / 1.4;
    if (gone >= 1) return;
    const angle = 0.5 * gone;
    const far = 1 + 0.42 * gone;
    const up = y - galaxy.middle;
    this.dot(
      loose,
      (x * Math.cos(angle) - up * Math.sin(angle)) * far,
      galaxy.middle + (x * Math.sin(angle) + up * Math.cos(angle)) * far * mix(1, 0.8, gone),
      mix(1, 0.5, gone),
      0.7 * (1 - gone),
    );
  }

  /** At first the dots swarm in the heart of the galaxy: `gathered` of the way to its place this one has come. */
  private addGathering(time: number, age: number, late: number, light: number, x: number, y: number, gathered: number): void {
    const angle = 3 * (1 - gathered);
    const up = y - galaxy.middle;
    const own = late * 50 + time;
    const swarm = (70 * slowing(age / 1.2) + 30 * late) * (1 - gathered);
    this.dot(
      eyes,
      x * Math.cos(angle) - up * Math.sin(angle) + Math.cos(own) * swarm,
      galaxy.middle + (x * Math.sin(angle) + up * Math.cos(angle)) * mix(0.5, 1, gathered) + Math.sin(own) * swarm * 0.45,
      mix(0.7, 1, gathered),
      mix(light * 0.7, 0.62 + 0.38 * light, gathered),
    );
  }

  /** A dot of the thing that has burst: it flies off, hangs there for a moment, and the whirl carries it along into the eye. */
  private addBurst(number: number, since: number, last: number, hitX: number, hitY: number, scale: number, x: number, y: number): void {
    const drawing = this.things[last % 5]!;
    const at = (number % (drawing.length / 2)) * 2;
    const fromX = drawing[at]!;
    const fromY = drawing[at + 1]!;
    const own = chance(number + 71);
    const apart = slowing(since / 0.65);
    const angle = Math.atan2(fromY, fromX) + 1.5 * (own - 0.5);
    const far = (16 + 46 * chance(number + 133)) * apart;
    const way = smooth(0.3 + 0.3 * own, landsAfter(number), since);
    const turn = Math.sin(Math.PI * way) * (0.15 + 0.2 * own);
    const size = 1.62 * scale;
    const px = mix(hitX + fromX * size + Math.cos(angle) * far, x, way);
    const py = (mix(hitY + fromY * size + Math.sin(angle) * far * 0.72, y, way) - galaxy.middle) / 0.55;
    this.dot(
      eyes,
      px * Math.cos(turn) - py * Math.sin(turn),
      galaxy.middle + (px * Math.sin(turn) + py * Math.cos(turn)) * 0.55,
      mix(1.45 - 0.3 * apart, 1, way),
      0.78 + 0.22 * own + 0.4 * (1 - apart),
    );
  }

  // ---- The spark, and the rings

  private drawSpark(context: CanvasRenderingContext2D, time: number): void {
    const part = clamp(time / galaxy.burst);
    const y = mix(20, galaxy.middle, part * part);
    const tail = context.createLinearGradient(0, y - 60 * part, 0, y);
    tail.addColorStop(0, 'rgba(255, 255, 255, 0)');
    tail.addColorStop(1, 'rgba(255, 255, 255, 0.8)');
    context.strokeStyle = tail;
    context.lineWidth = 1.6;
    context.beginPath();
    context.moveTo(0, y - 60 * part);
    context.lineTo(0, y);
    context.stroke();
    context.fillStyle = '#fff';
    context.beginPath();
    context.arc(0, y, 1.6 + 1.4 * part, 0, TAU);
    context.fill();
  }

  private drawRing(context: CanvasRenderingContext2D, x: number, y: number, radius: number, flat: number, light: number): void {
    context.strokeStyle = `rgba(255, 255, 255, ${light.toFixed(3)})`;
    context.lineWidth = 1.2;
    context.beginPath();
    context.ellipse(x, y, radius, radius * flat, -0.13, 0, TAU);
    context.stroke();
  }
}
