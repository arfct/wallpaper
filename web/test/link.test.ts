import { readFileSync } from 'node:fs';
import { expect, test } from 'vitest';
import { parse } from '../src/core/color';
import { write } from '../src/core/line';
import { imageAddress, readLink, writeLink } from '../src/core/link';

interface Case {
  link: string;
  /** What the link holds, as the line the apps keep. */
  line: string;
  written: string;
  light?: number[];
  image?: string;
  place?: number[];
}
const links = JSON.parse(readFileSync(new URL('links.json', import.meta.url), 'utf8')) as {
  cases: Case[];
  hex: { link: string; colors: string[] };
  refused: string[];
  old: { hash: string; written: string }[];
};
const open = (link: string) => readLink({ search: `?${link}`, hash: '' });
const openOld = (link: string) => readLink({ hash: `#${link}` });

test.each(links.cases)('$link', ({ link, line, written, light, image, place }) => {
  const read = open(link)!;
  expect(write(read.spec)).toBe(line);
  expect(read.spec.light).toEqual(light);
  expect(read.image).toBe(image);
  const { x, y, zoom, turn } = read.place;
  expect([x, y, zoom, turn]).toEqual([...(place ?? [0.5, 0.5, 1]), 0].slice(0, 4));
  expect(writeLink(read)).toBe(written);
  expect(open(written)).toEqual(read);
  // As some apps send a link on, and as some people write one.
  expect(open(encodeURIComponent(link))).toEqual(read);
  // From when the parameters were after the #.
  expect(openOld(link)).toEqual(read);
  expect(openOld(encodeURIComponent(link))).toEqual(read);
  // What else is after a # is no part of it.
  expect(readLink({ search: `?${link}`, hash: '#feedback_token=1' })).toEqual(read);
});

test('hex colors are sRGB', () => {
  const { first, second } = open(links.hex.link)!.spec;
  expect([first, second]).toEqual(links.hex.colors.map(parse));
});

test.each(links.refused)('"%s" is no wallpaper', (link) => {
  expect(open(link)).toBeUndefined();
  expect(openOld(link)).toBeUndefined();
});

test.each(links.old)('an older link still opens', ({ hash, written }) => {
  expect(writeLink(openOld(hash)!)).toBe(written);
  expect(writeLink(openOld(encodeURIComponent(hash))!)).toBe(written);
  for (const bad of ['', '%', 'hello', 'light=0.1,0.2']) {
    expect(open(bad)).toBeUndefined();
    expect(openOld(bad)).toBeUndefined();
  }
});

test('an address too long to pass on is no image', () => {
  expect(imageAddress(`https://example.com/${'a'.repeat(2000)}`)).toBeDefined();
  expect(imageAddress(`https://example.com/${'a'.repeat(2048)}`)).toBeUndefined();
});
