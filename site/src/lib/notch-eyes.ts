// The one who waits at the notch, as the app draws it (Packages/Shell/Sources/Cards/NotchBuddyEyes.swift): four ovals, two eyes
// in the dark and two paws over the bright edge it looks from. The poses and their times are the app's; its sizes are for a
// height of 22, from the top of the open eyes to the tips of the paws, with the edge at 0. Pure: the server draws a still
// picture (components/agents/Eyes.astro), and the script plays the movements (scripts/agents/eyes.ts).

export type Mood = 'waiting' | 'asleep' | 'worried';

/** How it holds itself. */
export interface EyesPose {
  /** How far the eyes are shut, and the right one alone. */
  shut: number;
  wink: number;
  /** Which way the shut eyes bend: 0 down, asleep; 1 up, glad. */
  smile: number;
  /** The eyes get smaller and the brows come out of them. */
  worry: number;
  /** The middle of the eyes above the edge. */
  lift: number;
  /** Degrees, clockwise. */
  lean: number;
  /** Over 1 it is taller and narrower. */
  stretch: number;
  /** 0 is so deep in the dark that nothing is seen. */
  near: number;
  /** 1 is at home, in the notch. */
  away: number;
  /** How far each paw reaches over the edge. */
  left: number;
  right: number;
  /** A look aside of its own, on top of where it looks. */
  glance: number;
}

const awake: EyesPose = { shut: 0, wink: 0, smile: 0, worry: 0, lift: 10, lean: 0, stretch: 1, near: 1, away: 0, left: 1, right: 1, glance: 0 };

/** Deep in the dark and almost a turn away, so it comes and goes along the curl of Vortex's sign. */
export const gone: EyesPose = { ...awake, shut: 0.6, lift: 14, lean: -300, near: 0, away: 1, left: 0, right: 0 };
/** Under the edge, where a climb begins and a sink ends. */
export const behind: EyesPose = { ...awake, lift: -8, left: 0, right: 0 };

/** The still picture of a mood. */
export function still(mood: Mood): EyesPose {
  switch (mood) {
    case 'waiting':
      return awake;
    case 'asleep':
      return { ...awake, shut: 1, lift: 6.6, lean: 9, right: 1.3 };
    case 'worried':
      return { ...awake, worry: 1, lift: 7.5, left: 0.85, right: 0.85 };
  }
}

export type MovementName = 'climb' | 'sink' | 'leave' | 'blink' | 'glance' | 'doze' | 'wake';

/** A movement's poses, each with its second. */
export type Movement = readonly { at: number; pose: EyesPose }[];

const glad = { shut: 1, smile: 1, worry: 0 };
const noPaws = { left: 0, right: 0 };

/** The seconds before each pose on the way, and what it has different from the still picture `s`. */
const steps: Record<MovementName, (s: EyesPose) => [number, Partial<EyesPose>][]> = {
  climb: (s) => [
    [0.16, behind],
    [0.05, { lift: -8, left: 1.3, right: 0 }],
    [0.05, { lift: -8, right: 1.3 }],
    [0.06, { lift: -5, stretch: 1.1 }],
    [0.12, { lift: s.lift + 2.2, stretch: 1.1 }],
    [0.07, { lift: s.lift - 0.9, stretch: 0.93 }],
    [0.09, {}],
  ],
  sink: () => [[0.12, behind]],
  leave: () => [
    [0.08, { ...glad, lift: 6.8, stretch: 0.84 }],
    [0.1, { ...glad, ...noPaws, lift: 24, lean: -20, stretch: 1.25, away: 0.12 }],
    [0.09, { ...glad, ...noPaws, lift: 20, lean: -150, near: 0.75, away: 0.6 }],
    [0.09, { ...gone, ...glad }],
  ],
  blink: (s) => [
    [0.05, { shut: 1, lift: s.lift - 0.6 }],
    [0.03, { shut: 1, lift: s.lift - 0.6 }],
    [0.11, {}],
  ],
  glance: () => [
    [0.05, { shut: 0.6, glance: -0.6 }],
    [0.07, { glance: -1 }],
    [0.28, { glance: -1 }],
    [0.05, { shut: 0.6, glance: -0.4 }],
    [0.08, {}],
  ],
  doze: (s) => [
    [0.16, { shut: 0.55, lift: 8.8, lean: 0, right: 1 }],
    [0.09, { shut: 0.3, lift: 9.5, lean: 0, right: 1 }],
    [0.17, { lift: s.lift + 0.2, lean: 6, right: 1 }],
    [0.18, {}],
  ],
  wake: (s) => [
    [0.08, { shut: 0.35, wink: 1, lift: 6.8, lean: 7 }],
    [0.08, { shut: 0.25, wink: 1, lift: 6.8, lean: 6 }],
    [0.12, { lift: s.lift + 2.2, lean: -2, stretch: 1.1 }],
    [0.08, { lift: s.lift - 0.7, stretch: 0.96 }],
    [0.08, {}],
  ],
};

/** A movement that ends in `mood`, from the pose `from`: one that interrupts another goes on from where it is. */
export function movement(name: MovementName, mood: Mood, from: EyesPose, delay = 0): Movement {
  const rest = still(mood);
  const poses = [{ at: 0, pose: name === 'climb' ? behind : from }];
  let at = delay;
  for (const [seconds, change] of steps[name](rest)) {
    at += seconds;
    poses.push({ at, pose: { ...rest, ...change } });
  }
  return poses;
}

export const lengthOf = (moves: Movement): number => moves.at(-1)?.at ?? 0;

const names = Object.keys(awake) as (keyof EyesPose)[];

/** The pose `seconds` into a movement, on a smooth way through its poses, as SwiftUI's cubic keyframes. */
export function poseAt(moves: Movement, seconds: number): EyesPose {
  const next = moves.findIndex(({ at }) => at > seconds);
  const [a, b] = [moves[next - 1], moves[next]];
  if (!a || !b) return (next === 0 ? moves[0] : moves.at(-1))?.pose ?? awake;
  const [before, after] = [moves[next - 2], moves[next + 1]];
  const span = b.at - a.at;
  const t = (seconds - a.at) / span;
  const pose = { ...b.pose };
  for (const name of names) {
    // Where it comes from and where it goes on to give the speed at each pose; it starts and ends at rest.
    const leaves = before ? ((b.pose[name] - before.pose[name]) / (b.at - before.at)) * span : 0;
    const arrives = after ? ((after.pose[name] - a.pose[name]) / (after.at - a.at)) * span : 0;
    pose[name] =
      (2 * t ** 3 - 3 * t ** 2 + 1) * a.pose[name] +
      (t ** 3 - 2 * t ** 2 + t) * leaves +
      (3 * t ** 2 - 2 * t ** 3) * b.pose[name] +
      (t ** 3 - t ** 2) * arrives;
  }
  return pose;
}

/** Where it looks: -1…1 on both axes, down is positive. */
export interface Look {
  x: number;
  y: number;
}

/** What a pose looks like, as attributes of the drawing. */
export interface EyesPicture {
  /** The `transform` of both eyes together. */
  head: string;
  /** Each eye's own `transform` and `d`, the left one first. */
  eyes: { transform: string; d: string }[];
  /** The middle of each paw, or null for one that doesn't reach over the edge. */
  paws: (number | null)[];
  isSeen: boolean;
}

const clamp = (n: number, low = 0, high = 1) => Math.min(high, Math.max(low, n));
const f = (n: number) => +n.toFixed(2);
const sides = [-1, 1] as const;

export function pictureOf(pose: EyesPose, look: Look = { x: 0, y: 0 }): EyesPicture {
  const x = clamp(look.x + pose.glance, -1, 1);
  const y = clamp(look.y, -1, 1);
  const near = Math.max(pose.near, 0);
  return {
    head: `translate(${f(x * 2.8)} ${f(y * 1.5 - pose.lift)}) rotate(${f(pose.lean + x * 3)}) scale(${f(near / pose.stretch)} ${f(near * pose.stretch)})`,
    eyes: sides.map((side) => {
      // The eye at the side it looks to is farther away. Shut they are wider.
      const far = Math.max(0, x * side);
      const shut = clamp(side < 0 ? pose.shut : Math.max(pose.shut, pose.wink));
      return {
        transform: `translate(${f(side * (6.1 + 0.7 * shut - 0.4 * Math.abs(x)))} 0) scale(${f(1 - 0.16 * far)} ${f(1 - 0.05 * far)})`,
        d: eye(side, shut, pose),
      };
    }),
    paws: [pose.left, pose.right].map((reach) => (reach > 0 ? f(reach * 4.6 - 4.6) : null)),
    isSeen: near > 0.02,
  };
}

/** Two curves, the lids, and in worry a line above them. A round pen goes over it all, so nothing has a sharp corner. */
function eye(side: number, shut: number, pose: EyesPose): string {
  const worry = clamp(pose.worry);
  const half = 3.8 + 0.8 * shut - 0.7 * worry;
  const open = 8.2 - 2.5 * worry;
  // Where the lids meet: a little down in sleep, up in a smile. Shut, they bend softer.
  const line = 2.4 - 6.9 * pose.smile;
  const soft = half * (1 - 0.5 * shut);
  const upper = shut * (line + open) - open;
  const lower = shut * (line - open) + open;
  const lids = `M${f(-half)} 0C${f(-soft)} ${f(upper)} ${f(soft)} ${f(upper)} ${f(half)} 0C${f(soft)} ${f(lower)} ${f(-soft)} ${f(lower)} ${f(-half)} 0Z`;
  const brow = 1.6 * worry - 0.6;
  if (brow <= 0) return lids;
  return `${lids}M${f(side * 4 * brow)} ${f(-8.6 * brow)}L${f(side * -2.4 * brow)} ${f(-10.8 * brow)}`;
}
