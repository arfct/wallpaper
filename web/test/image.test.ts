import { afterEach, expect, test, vi } from 'vitest';
import { image, open } from '../src/image';

const ask = (url: string, site = 'same-origin') =>
  image(
    new Request(`https://wallpaper.fyi/image?url=${encodeURIComponent(url)}`, {
      headers: { 'Sec-Fetch-Site': site },
    }),
  );
const png = { 'Content-Type': 'image/png' };
const answers = (...all: Response[]) => {
  const fetch = vi.fn(async (_: URL) => all.shift()!);
  vi.stubGlobal('fetch', fetch);
  return fetch;
};
afterEach(() => vi.unstubAllGlobals());

test('an image comes with its type and nothing else of its site', async () => {
  answers(new Response('png', { headers: { ...png, 'Set-Cookie': 'a=1' } }));
  const response = await ask('https://example.com/a.png');
  expect(response.status).toBe(200);
  expect(await response.text()).toBe('png');
  expect(response.headers.get('Content-Type')).toBe('image/png');
  expect(response.headers.get('Set-Cookie')).toBeNull();
  expect(response.headers.get('X-Content-Type-Options')).toBe('nosniff');
});

test.each(['cross-site', 'same-site', 'none'])('a request from %s is refused', async (site) => {
  const fetch = answers();
  expect((await ask('https://example.com/a.png', site)).status).toBe(403);
  expect(fetch).not.toHaveBeenCalled();
});

test.each([
  'http://example.com/a.png',
  'https://localhost/a.png',
  'https://127.0.0.1/a.png',
  'https://2130706433/a.png',
  'https://[::1]/a.png',
  'https://nas.local/a.png',
  'https://example.com:8443/a.png',
  'https://me:secret@example.com/a.png',
  'https://wallpaper.fyi/image?url=x',
  'file:///etc/hosts',
])('%s is not on the public web', (url) => {
  expect(open(new URL(url))).toBe(false);
});

test('a redirect is followed, and checked as the first address is', async () => {
  const to = (Location: string) => new Response(null, { status: 302, headers: { Location } });
  const fetch = answers(to('/b.png'), new Response('b', { headers: png }));
  expect(await (await ask('https://example.com/a.png')).text()).toBe('b');
  expect(String(fetch.mock.calls[1][0])).toBe('https://example.com/b.png');
  answers(to('https://10.0.0.1/b.png'));
  expect((await ask('https://example.com/a.png')).status).toBe(502);
});

test.each(['text/html', 'image/svg+xml', ''])('%s is not an image', async (type) => {
  answers(new Response('<svg/>', { headers: { 'Content-Type': type } }));
  expect((await ask('https://example.com/a')).status).toBe(415);
});

test('an image that says or turns out to be too large is refused', async () => {
  const large = 26 * 1024 * 1024;
  answers(new Response('a', { headers: { ...png, 'Content-Length': String(large) } }));
  expect((await ask('https://example.com/a.png')).status).toBe(413);
  answers(new Response(new Uint8Array(large), { headers: png }));
  const response = await ask('https://example.com/a.png');
  await expect(response.arrayBuffer()).rejects.toThrow();
});
