import { NextResponse, type NextRequest } from 'next/server';

export function proxy(request: NextRequest) {
  const hostname = request.nextUrl.hostname.toLowerCase();
  const noindex =
    process.env.VERCEL_ENV !== 'production' ||
    hostname === 'dev.listengeet.com' ||
    hostname.endsWith('.vercel.app');
  const response = NextResponse.next();
  if (noindex) response.headers.set('X-Robots-Tag', 'noindex, nofollow');
  return response;
}
