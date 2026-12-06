import { NextResponse, type NextRequest } from 'next/server';

export async function proxy(request: NextRequest) {
  const hostname = request.nextUrl.hostname.toLowerCase();
  const noindex =
    process.env.VERCEL_ENV !== 'production' ||
    hostname === 'dev.listengeet.com' ||
    hostname.endsWith('.vercel.app');
  const response = NextResponse.next();
  if (noindex) response.headers.set('X-Robots-Tag', 'noindex, nofollow');

  const trackMatch = request.nextUrl.pathname.match(/^\/t\/([^/]+)$/);
  const api = process.env.NEXT_PUBLIC_API_URL?.replace(/\/$/, '');
  if (trackMatch && api && (request.method === 'GET' || request.method === 'HEAD')) {
    let id: string;
    try {
      id = decodeURIComponent(trackMatch[1]!);
    } catch {
      return response;
    }
    const forwardedHeaders = new Headers();
    for (const key of ['x-forwarded-for', 'x-real-ip']) {
      const value = request.headers.get(key);
      if (value) forwardedHeaders.set(key, value);
    }
    const lookup = await fetch(`${api}/api/tracks/${encodeURIComponent(id)}`, {
      method: 'GET',
      headers: forwardedHeaders,
      cache: 'no-store',
    }).catch(() => null);
    if (lookup?.status === 410) {
      return new Response(
        '<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="robots" content="noindex,nofollow"><title>Song removed | Geet</title></head><body><main><h1>This song is no longer available</h1><p>This song has been removed from Geet.</p><a href="/">Go to Geet</a> · <a href="/search">Search songs</a></main></body></html>',
        {
          status: 410,
          headers: {
            'Content-Type': 'text/html; charset=utf-8',
            'Cache-Control': 'no-store',
            'X-Robots-Tag': 'noindex, nofollow',
          },
        },
      );
    }
  }
  return response;
}
