import { expect, test } from 'vitest';
import site from '../src/site';

const YEAR = 'public, max-age=31536000, immutable';

/** What the site answers when the files answer `status`, with the header `_headers` gives /assets/. */
const answer = (status: number, url = 'https://wallpaper.fyi/assets/index.js') =>
  site.fetch(new Request(url), {
    ASSETS: {
      fetch: async () => new Response(null, { status, headers: { 'Cache-Control': YEAR } }),
    },
  });

test.each([200, 304])('a %i is kept for a year', async (status) => {
  const response = await answer(status);
  expect(response.status).toBe(status);
  expect(response.headers.get('Cache-Control')).toBe(YEAR);
});

test.each([404, 500])('a %i is never kept', async (status) => {
  const response = await answer(status);
  expect(response.status).toBe(status);
  expect(response.headers.get('Cache-Control')).toBe('no-store');
});

test('www goes to the bare domain', async () => {
  const response = await answer(200, 'https://www.wallpaper.fyi/privacy?a=1');
  expect(response.status).toBe(301);
  expect(response.headers.get('Location')).toBe('https://wallpaper.fyi/privacy?a=1');
});

test('/edit is the page, and /edit/ goes to it', async () => {
  const asked: string[] = [];
  const env = {
    ASSETS: {
      fetch: async (request: Request) => {
        asked.push(request.url);
        return new Response('page');
      },
    },
  };
  const page = await site.fetch(new Request('https://wallpaper.fyi/edit?a=1'), env);
  expect(await page.text()).toBe('page');
  expect(asked).toEqual(['https://wallpaper.fyi/?a=1']);
  const slash = await site.fetch(new Request('https://wallpaper.fyi/edit/'), env);
  expect(slash.status).toBe(301);
  expect(slash.headers.get('Location')).toBe('https://wallpaper.fyi/edit');
});

test('Apple is told which App Clip opens the links', async () => {
  const response = await answer(
    404,
    'https://wallpaper.fyi/.well-known/apple-app-site-association',
  );
  expect(response.status).toBe(200);
  expect(response.headers.get('Content-Type')).toContain('application/json');
  expect(await response.json()).toEqual({
    appclips: { apps: ['TVA9Z8LD95.com.artifact.wallpaper.clip'] },
  });
});
