import { expect, test } from 'vitest';
import { readAddress, writeAddress } from '../src/core/address';
import { read, write } from '../src/core/line';

const LINE = 'gradient 0.80000 0.15500 62.000 texture damask 0.600 1.000 reflect 0.500';
const OLD = `#${LINE.replaceAll(' ', '_')}`;

test('an address from before the light opens as it did, and is written the same', () => {
  const spec = readAddress(OLD);
  expect(spec).toEqual(read(LINE));
  expect(`#${writeAddress(spec!)}`).toBe(OLD);
});

test('a moved light follows the line and comes back', () => {
  const spec = { ...read(LINE)!, light: [0.25, 0.8] as [number, number] };
  const address = writeAddress(spec);
  expect(address).toBe(`${OLD.slice(1)}&light=0.250,0.800`);
  expect(readAddress(`#${address}`)).toEqual(spec);
  // As some apps send a link on.
  expect(readAddress(`#${encodeURIComponent(address)}`)).toEqual(spec);
});

test('a light off the picture is brought to its edge', () => {
  expect(readAddress(`${OLD}&light=-1,7`)?.light).toEqual([0, 1]);
});

test.each(['light=', 'light=1', 'light=a,b', 'light=1,', 'light=0.1,0.2,0.3', 'more=1'])(
  'the colors open without %s',
  (part) => {
    const spec = readAddress(`${OLD}&${part}`);
    expect(write(spec!)).toBe(LINE);
    expect(spec?.light).toBeUndefined();
  },
);

test('what is not an address is refused', () => {
  for (const bad of ['', '#', '#%', '#hello', '#light=0.1,0.2']) {
    expect(readAddress(bad)).toBeUndefined();
  }
});
