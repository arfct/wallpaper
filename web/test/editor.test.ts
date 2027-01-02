import { expect, test } from 'vitest';
import { bottom, top } from '../src/core/color';
import { read, write } from '../src/core/line';
import { BLENDS, lookup, OFFERED } from '../src/core/wash';
import { Editor } from '../src/editor';

const editor = (line: string) => {
  const spec = read(line);
  if (!spec) throw new Error(line);
  return new Editor(spec);
};
const THREE = 'gradient 0.80000 0.15500 62.000 0.40000 0.13500 300.000 mid 0.66000 0.23500 12.000';

test('swapping turns the colors over, and twice puts them back', () => {
  const made = editor(`${THREE} 0.300`);
  made.swap();
  expect(write(made.spec)).toBe(
    'gradient 0.40000 0.13500 300.000 0.80000 0.15500 62.000 mid 0.66000 0.23500 12.000 0.700',
  );
  made.swap();
  expect(write(made.spec)).toBe(`${THREE} 0.300`);
});

test('swapping Auto makes it Custom, the other way up', () => {
  const made = editor('gradient 0.66000 0.23500 12.000');
  const was = made.spec;
  made.swap();
  expect(made.type).toBe('custom');
  expect(made.spec.first).toEqual(bottom(was));
  expect(made.spec.second).toEqual(top(was));
});

test('swapping turns Recolor over', () => {
  const made = editor(`${THREE} 0.300`);
  const was = lookup(made.spec, 'duotone');
  made.swap();
  const now = lookup(made.spec, 'duotone');
  expect([...now.slice(0, 3)]).toEqual([...was.slice(-3)]);
  expect([...now.slice(-3)]).toEqual([...was.slice(0, 3)]);
});

test('a photo starts with the lighter color on top', () => {
  const made = editor(`${THREE} 0.300`);
  const photo = { id: 0, file: new Blob(), w: 400, h: 200 };
  made.load(photo);
  expect(write(made.spec)).toBe(`${THREE} 0.300`);
  made.swap();
  made.load(photo);
  expect(write(made.spec)).toBe(`${THREE} 0.300`);
});

test("blur is the photo's, and stays through another blend", () => {
  const made = editor(`${THREE} 0.300`);
  const photo = { id: 0, file: new Blob(), w: 400, h: 200 };
  made.load(photo);
  expect(made.blur).toBe(1);
  expect(write(made.look)).toMatch(/ wash duotone 1.000$/);
  made.blur = 0.5;
  made.blend = 'multiply';
  expect(write(made.look)).toMatch(/ wash multiply 1.000 1.000 0.500$/);
  expect(read(write(made.look))?.wash?.blur).toBe(0.5);
  made.blur = 3;
  expect(made.blur).toBe(2);
  made.load(photo);
  expect(made.blur).toBe(1);
});

test('effects are added and taken off apart', () => {
  const made = editor(`${THREE} 0.500`);
  made.addTexture();
  made.bend('vertical');
  made.addHighlight();
  made.remove('texture');
  expect(made.spec.curve).toBeDefined();
  expect(made.spec.reflect).toBeGreaterThan(0);
  made.bend();
  made.highlight = undefined;
  expect(write(made.spec)).toBe(`${THREE} 0.500`);
});

test('an effect turned on again is as it was', () => {
  const made = editor(`${THREE} 0.500`);
  made.add('texture');
  made.add('highlight');
  made.lamp = [2, 0.4];
  made.highlight = 0.3;
  made.bend('pillow');
  made.curve = -0.2;
  made.load({ id: 0, file: new Blob(), w: 400, h: 200 });
  made.pinchPhoto(made.photoPlace, 2, 30, [50, 100], [100, 200]);
  made.blend = 'multiply';
  const { look, photoPlace } = made;
  for (const effect of ['photo', 'texture', 'curve', 'highlight'] as const) {
    made.remove(effect);
    expect(made.has(effect)).toBe(false);
    made.add(effect);
  }
  expect(made.look).toEqual(look);
  expect(made.spec.light).toEqual([1, 0.4]);
  expect(made.photoPlace).toEqual(photoPlace);
});

test('a chosen photo takes the place of one turned off', () => {
  const made = editor(`${THREE} 0.500`);
  made.load({ id: 0, file: new Blob(), w: 400, h: 200 });
  made.remove('photo');
  made.load({ id: 1, file: new Blob(), w: 400, h: 200 });
  made.remove('photo');
  made.add('photo');
  expect(made.photo?.id).toBe(1);
});

test("a photo's place goes with it and not into the colors", () => {
  const made = editor(`${THREE} 0.500`);
  made.load({ id: 0, file: new Blob(), w: 400, h: 200 });
  made.pinchPhoto(made.photoPlace, 2, 0, [50, 100], [100, 200]);
  made.movePhoto(made.photoPlace, 40, 0, [100, 200]);
  expect(made.photoPlace.zoom).toBe(2);
  expect(made.photoPlace.x).toBeCloseTo(0.45);
  expect(write(made.spec)).toBe(`${THREE} 0.500`);
  made.load({ id: 1, file: new Blob(), w: 400, h: 200 });
  expect(made.photoPlace).toEqual({ x: 0.5, y: 0.5, zoom: 1, turn: 0 });
});

test('values are kept as whole percents, inside their ranges', () => {
  const made = editor(`${THREE} 0.500`);
  made.add('texture');
  made.size = 1.23456;
  expect(made.size).toBe(1.23);
  made.size = 9;
  expect(made.size).toBe(2);
  made.add('curve');
  made.curve = -0.12345;
  expect(made.spec.curve?.amount).toBe(-0.12);
  made.moveBias(0.3333);
  expect(made.spec.bias).toBe(0.33);
});

test('bending the other way starts from flat', () => {
  const made = editor(`${THREE} 0.500 curve vertical 0.700`);
  made.turn('vertical');
  expect(made.spec.curve?.amount).toBe(0.7);
  made.turn('horizontal');
  expect(made.spec.curve).toEqual({ axis: 'horizontal', amount: 0 });
});

test('the blend menu goes from Recolor to Fade', () => {
  const labels = OFFERED.map((blend) => BLENDS[blend].label);
  expect(labels).toEqual(['Recolor', 'Darken', 'Lighten', 'Soft', 'Bold', 'Tint', 'Fade']);
});

test('a blend starts whole, Fade at half, and each keeps its own strength', () => {
  const made = editor('solid 0.50000 0.10000 250.000');
  for (const blend of OFFERED) {
    made.blend = blend;
    expect(made.wash.amount, BLENDS[blend].label).toBe(blend === 'tint' ? 0.5 : 1);
  }
  made.strength = 0.3;
  made.blend = 'duotone';
  made.blend = OFFERED[OFFERED.length - 1];
  expect(made.wash.amount).toBe(0.3);
});
