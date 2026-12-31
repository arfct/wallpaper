import { image } from './image';

/** Sends www.wallpaper.fyi to wallpaper.fyi, tells Apple and Android which apps open its links, fetches a link's image, and answers /edit with the page, which opens its editor there. Everything else is a file. */
interface Env {
  ASSETS: { fetch(request: Request): Promise<Response> };
  /** How often one address can have an image fetched. */
  IMAGES?: { limit(of: { key: string }): Promise<{ success: boolean }> };
}

/** Apple takes this only as JSON, and not through a redirect. */
const ASSOCIATION = {
  applinks: {
    details: [
      {
        appIDs: ['TVA9Z8LD95.com.artifact.wallpaper'],
        // Only with a wallpaper in it: the editor by itself is the site's.
        components: [
          { '/': '/edit', '#': '?*' },
          { '/': '/edit', '?': { colors: '?*' } },
          { '/': '/edit', '?': { image: '?*' } },
        ],
      },
    ],
  },
  appclips: { apps: ['TVA9Z8LD95.com.artifact.wallpaper.clip'] },
};

/** The certificate Google Play signs the app with. */
const ANDROID = [
  {
    relation: ['delegate_permission/common.handle_all_urls'],
    target: {
      namespace: 'android_app',
      package_name: 'com.artifact.wallpaper',
      sha256_cert_fingerprints: [
        'E7:FD:8D:52:2E:51:1B:D4:61:C0:D8:4B:81:50:69:6F:CB:B4:83:E2:23:52:6E:07:C8:B9:4D:42:3F:0F:33:51',
      ],
    },
  },
];

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    if (url.hostname === 'www.wallpaper.fyi') {
      url.hostname = 'wallpaper.fyi';
      return Response.redirect(url.href, 301);
    }
    if (url.pathname === '/.well-known/apple-app-site-association')
      return Response.json(ASSOCIATION);
    if (url.pathname === '/.well-known/assetlinks.json') return Response.json(ANDROID);
    if (url.pathname === '/image') {
      const key = request.headers.get('CF-Connecting-IP') ?? '';
      if (env.IMAGES && !(await env.IMAGES.limit({ key })).success)
        return new Response(null, { status: 429, headers: { 'Cache-Control': 'no-store' } });
      return image(request);
    }
    // The page's own addresses are relative, so a slash after it would lose them.
    if (url.pathname === '/edit/') {
      url.pathname = '/edit';
      return Response.redirect(url.href, 301);
    }
    const page = url.pathname === '/edit';
    if (page) url.pathname = '/';
    const file = await env.ASSETS.fetch(page ? new Request(url, request) : request);
    if (file.status < 400) return file;
    // `_headers` has browsers keep whatever is under /assets/ for a year, a 404 too. While a deploy
    // spreads, a page can ask the other version for its script, and would stay broken.
    const missing = new Response(file.body, file);
    missing.headers.set('Cache-Control', 'no-store');
    return missing;
  },
};
