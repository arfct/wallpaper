import { expect, test } from 'vitest';
import { bottom, top } from '../src/core/color';
import { read, write } from '../src/core/line';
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

test('effects are added and taken off apart', () => {
  const made = editor(`${THREE} 0.500`);
  made.addTexture();
  made.bend('vertical');
  made.addHighlight();
  made.removeTexture();
  expect(made.spec.curve).toBeDefined();
  expect(made.spec.reflect).toBeGreaterThan(0);
  made.bend();
  made.highlight = undefined;
  expect(write(made.spec)).toBe(`${THREE} 0.500`);
});
