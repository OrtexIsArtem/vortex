import { describe, expect, it } from 'vitest';
import { behind, gone, lengthOf, movement, pictureOf, poseAt, still, type MovementName } from './notch-eyes';

const names: MovementName[] = ['climb', 'sink', 'leave', 'blink', 'glance', 'doze', 'wake'];

describe('pictureOf', () => {
  it('draws it awake: two open eyes 10 above the edge, and a paw at each side over it', () => {
    const picture = pictureOf(still('waiting'));
    expect(picture.head).toBe('translate(0 -10) rotate(0) scale(1 1)');
    expect(picture.eyes.map(({ transform }) => transform)).toEqual(['translate(-6.1 0) scale(1 1)', 'translate(6.1 0) scale(1 1)']);
    expect(picture.paws).toEqual([0, 0]);
    expect(picture.isSeen).toBe(true);
  });

  it('draws it asleep: both eyes shut, and nothing of it at home in the notch', () => {
    expect(pictureOf(still('asleep')).eyes[0]?.d).not.toBe(pictureOf(still('waiting')).eyes[0]?.d);
    expect(pictureOf(gone)).toMatchObject({ isSeen: false, paws: [null, null] });
    expect(pictureOf(behind).paws).toEqual([null, null]);
  });

  it('turns to where it looks, and no farther than its eyes go', () => {
    const right = pictureOf(still('waiting'), { x: 1, y: 0 });
    expect(right.head).toBe('translate(2.8 -10) rotate(3) scale(1 1)');
    // The right eye is the farther one then.
    expect(right.eyes[1]?.transform).toContain('scale(0.84 0.95)');
    expect(pictureOf(still('waiting'), { x: 9, y: 9 })).toEqual(pictureOf(still('waiting'), { x: 1, y: 1 }));
  });

  it('raises its brows only in worry', () => {
    expect(pictureOf(still('waiting')).eyes[0]?.d).toMatch(/Z$/);
    expect(pictureOf(still('worried')).eyes[0]?.d).toMatch(/ZM.*L/);
  });
});

describe('a movement', () => {
  it('begins where it was and ends at rest in its mood, or out of sight', () => {
    for (const name of names) {
      const moves = movement(name, 'waiting', still('waiting'));
      expect(poseAt(moves, 0), name).toEqual(name === 'climb' ? behind : still('waiting'));
      const end = poseAt(moves, lengthOf(moves));
      if (name === 'leave') expect(pictureOf(end).isSeen).toBe(false);
      else expect(end, name).toEqual(name === 'sink' ? behind : still('waiting'));
    }
  });

  it('goes through its poses in between, and waits for its delay first', () => {
    const blink = movement('blink', 'waiting', still('waiting'));
    expect(poseAt(blink, 0.06).shut).toBeGreaterThan(0.9);
    const late = movement('climb', 'waiting', gone, 1);
    expect(poseAt(late, 0.5).lift).toBeCloseTo(behind.lift);
    expect(lengthOf(late)).toBeCloseTo(lengthOf(movement('climb', 'waiting', gone)) + 1);
  });

  it('is over in a second: nobody waits for it', () => {
    for (const name of names) expect(lengthOf(movement(name, 'waiting', gone)), name).toBeLessThan(1);
  });
});
