import { expect, test } from 'vitest';
import { bent, percent, RANGES, type Range, snap } from '../src/slider';

test.each(Object.entries(RANGES) as [string, Range][])('%s is caught by its stops', (_, range) => {
  const length = range.max - range.min;
  for (const stop of range.stops) {
    for (const off of [-0.029, 0, 0.029]) {
      expect(snap(stop + off * length, range)).toBe(stop);
    }
    for (const off of [-0.045, 0.045]) {
      const value = stop + off * length;
      if (value > range.min && value < range.max) expect(snap(value, range)).not.toBe(stop);
    }
  }
});

test('between stops it is a whole percent, and past an end it is the end', () => {
  expect(snap(0.3712, RANGES.depth)).toBe(0.37);
  expect(snap(-4, RANGES.curve)).toBe(-1);
  expect(snap(4, RANGES.size)).toBe(2);
});

test('values are shown and said', () => {
  expect(percent(0.5)).toBe('50%');
  expect(percent(-0.5)).toBe('−50%');
  expect(percent(-0)).toBe('0%');
  expect(bent(-0.5)).toBe('50% concave');
  expect(bent(0.25)).toBe('25% convex');
});
