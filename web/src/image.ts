/**
 * Answers /image?url=… with an image from another site. Few sites let a page read their
 * images, and the page has to read one to draw it. It is only for this site's own pages.
 */
const LARGEST = 25 * 1024 * 1024;
const HOPS = 4;
const TYPES = /^image\/(jpeg|png|webp|avif|gif|heic|heif|bmp|tiff)$/;

/** Whether `url` is on the public web, by its name. */
export function open(url: URL): boolean {
  const { protocol, hostname, port, username, password } = url;
  return (
    protocol === 'https:' &&
    !port &&
    !username &&
    !password &&
    // A name, not a number: no address inside a network, and not this site again.
    /\.[a-z][a-z0-9-]*$/.test(hostname) &&
    !/\.(local|localhost|internal|home\.arpa)$/.test(hostname) &&
    !/(^|\.)wallpaper\.fyi$/.test(hostname)
  );
}

const refuse = (status: number) =>
  new Response(null, { status, headers: { 'Cache-Control': 'no-store' } });

/** Follows redirects by hand, so that each is checked too. */
async function get(from: URL): Promise<Response | undefined> {
  let url = from;
  for (let hop = 0; hop <= HOPS; hop++) {
    if (!open(url)) return undefined;
    const response = await fetch(url, {
      redirect: 'manual',
      headers: { Accept: 'image/*', 'User-Agent': 'ArtifactWallpaper (+https://wallpaper.fyi)' },
      signal: AbortSignal.timeout(20_000),
    });
    const next = response.headers.get('Location');
    if (response.status < 300 || response.status > 399 || !next) return response;
    if (!URL.canParse(next, url)) return undefined;
    url = new URL(next, url);
  }
  return undefined;
}

export async function image(request: Request): Promise<Response> {
  if (request.method !== 'GET') return refuse(405);
  if (request.headers.get('Sec-Fetch-Site') !== 'same-origin') return refuse(403);
  const asked = new URL(request.url).searchParams.get('url') ?? '';
  if (!URL.canParse(asked) || !open(new URL(asked))) return refuse(400);
  let response: Response | undefined;
  try {
    response = await get(new URL(asked));
  } catch {
    return refuse(502);
  }
  if (!response?.ok || !response.body) return refuse(502);
  const type = (response.headers.get('Content-Type') ?? '').split(';')[0].trim().toLowerCase();
  if (!TYPES.test(type)) return refuse(415);
  if (Number(response.headers.get('Content-Length')) > LARGEST) return refuse(413);
  let length = 0;
  const limit = new TransformStream<Uint8Array, Uint8Array>({
    transform(chunk, out) {
      length += chunk.length;
      if (length > LARGEST) out.error(new Error('too large'));
      else out.enqueue(chunk);
    },
  });
  return new Response(response.body.pipeThrough(limit), {
    headers: {
      'Content-Type': type,
      'Cache-Control': 'private, max-age=3600',
      'Content-Security-Policy': "default-src 'none'; sandbox",
      'Cross-Origin-Resource-Policy': 'same-origin',
      'X-Content-Type-Options': 'nosniff',
    },
  });
}
