import { expect, test } from 'vitest';
import { parse, type Spec } from '../src/core/color';
import { PALETTES, random } from '../src/core/palettes';

test('offers the palettes a gradient holds', () => {
  expect(PALETTES.filter((p) => p.length === 2)).toHaveLength(124);
  expect(PALETTES.filter((p) => p.length === 3)).toHaveLength(175);
  expect(PALETTES[0]).toEqual([parse('#d96629'), parse('#0093a5')]);
});

test('a random palette keeps the texture and is never the same', () => {
  const texture = { kind: 'linen', depth: 0.6, size: 1 } as const;
  let spec: Spec = { first: { l: 0.2, c: 0, h: 0 }, gradient: false, bias: 0.3, texture };
  for (let i = 0; i < 200; i++) {
    const next = random(spec);
    expect(next).not.toEqual(spec);
    expect(next).toMatchObject({ gradient: true, bias: 0.5, texture });
    spec = next;
  }
});
