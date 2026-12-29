import { expect, test } from 'vitest';
import type { Spec } from '../src/core/color';
import { CONTRAST, caught, GRADIENTS, ink, next, turned } from '../src/sequence';

const [a, b] = GRADIENTS;
const linen = { kind: 'linen', depth: 0.6, size: 1 } as const;
const damask = { kind: 'damask', depth: 0.6, size: 1 } as const;

test('there are many colors, and words can be read on each', () => {
  expect(GRADIENTS.length).toBeGreaterThan(100);
  for (const spec of GRADIENTS) expect(ink(spec).contrast).toBeGreaterThanOrEqual(CONTRAST);
  expect(new Set(GRADIENTS.map((spec) => ink(spec).ink)).size).toBe(2);
});

test('ink is white on black, and black on white', () => {
  const solid = (l: number): Spec => ({ first: { l, c: 0, h: 0 }, gradient: false, bias: 0.5 });
  expect(ink(solid(0))).toEqual({ ink: 'white', contrast: expect.closeTo(21, 1) });
  expect(ink(solid(1))).toEqual({ ink: 'black', contrast: expect.closeTo(21, 1) });
});

test('ink goes by the lowest color', () => {
  const light = { l: 0.95, c: 0, h: 0 };
  const dark = { l: 0.2, c: 0, h: 0 };
  const spec = { gradient: true, bias: 0.5 };
  expect(ink({ ...spec, first: light, second: dark }).ink).toBe('white');
  expect(ink({ ...spec, first: dark, second: light }).ink).toBe('black');
});

test('each wallpaper differs from the one before it', () => {
  const look = ({ first, second, texture }: Spec) => JSON.stringify([first, second, texture]);
  let now = next();
  let changes = 0;
  for (let i = 0; i < 300; i++) {
    const then = next(now);
    if (look(then) !== look(now)) changes++;
    now = then;
  }
  // The same colors can come up again, one time in hundreds.
  expect(changes).toBeGreaterThan(290);
});

test('a turn starts and ends at the two it is between', () => {
  const from = { ...a, texture: linen };
  const to = { ...b, texture: damask };
  const start = turned(from, to, 0);
  expect(start.first.l).toBeCloseTo(from.first.l);
  expect(start.second?.c).toBeCloseTo(from.second!.c);
  expect(start.texture).toEqual(linen);
  expect(turned(from, to, 1)).toBe(to);
});

test('a texture half risen goes on rising under other colors', () => {
  const at = (t: number) =>
    turned({ ...a, texture: { ...linen, depth: 0.2 } }, { ...b, texture: linen }, t).texture?.depth;
  expect(at(0)).toBeCloseTo(0.2);
  expect(at(0.5)).toBeCloseTo(0.4);
  expect(at(1)).toBe(0.6);
});

test('a turn can start at one color', () => {
  const solid: Spec = { first: { l: 0.5, c: 0.1, h: 30 }, gradient: false, bias: 0.5 };
  const start = turned(solid, b, 0);
  for (const color of [start.first, start.mid, start.second]) expect(color?.l).toBeCloseTo(0.5);
});

test('a texture is flat when it gives way to another', () => {
  const at = (t: number) => turned({ ...a, texture: linen }, { ...b, texture: damask }, t).texture;
  expect(at(0.34)?.kind).toBe('linen');
  expect(at(0.34)?.depth).toBeLessThan(0.01);
  expect(at(0.36)).toMatchObject({ kind: 'damask', depth: 0 });
  expect(at(0.6)?.depth).toBe(0);
  expect(at(0.9)?.depth).toBeGreaterThan(0.3);
});

test('the editor gets no texture too faint to see', () => {
  expect(caught({ ...a, texture: { ...linen, depth: 0.02 } }).texture).toBeUndefined();
  expect(caught({ ...a, texture: { ...linen, depth: 0.3333 } }).texture?.depth).toBe(0.33);
});
