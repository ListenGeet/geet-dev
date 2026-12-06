import type { NextConfig } from 'next';
import { assertEnv, webEnv, webSecurityHeaders } from '@geet/shared';

// Fails the build when REQUIRE_ENV=1 and a required variable is missing (docs/12).
assertEnv('web', webEnv, process.env);

const isDev = process.env.NODE_ENV !== 'production';
const noindexBuild = process.env.VERCEL_ENV !== 'production';
const apiUrl = process.env.NEXT_PUBLIC_API_URL?.replace(/\/$/, '');

const config: NextConfig = {
  distDir: process.env.GEET_AUDIT_DIST_DIR ?? '.next',
  reactStrictMode: true,
  poweredByHeader: false,
  transpilePackages: ['@geet/shared'],
  async headers() {
    return [
      {
        source: '/:path*',
        headers: [
          ...webSecurityHeaders({ dev: isDev, extraConnect: apiUrl ? [apiUrl] : [] }),
          // Preview and development deployments must never be indexed.
          ...(noindexBuild ? [{ key: 'X-Robots-Tag', value: 'noindex, nofollow' }] : []),
        ],
      },
      // The service worker must never be served from a stale cache.
      {
        source: '/sw.js',
        headers: [
          { key: 'Cache-Control', value: 'no-cache, max-age=0, must-revalidate' },
          { key: 'Service-Worker-Allowed', value: '/' },
        ],
      },
      ...[
        '/admin/:path*',
        '/assistant/:path*',
        '/chat/:path*',
        '/email/unsubscribe/:path*',
        '/friends/:path*',
        '/j/:path*',
        '/jam/:path*',
        '/jams/:path*',
        '/library/:path*',
        '/onboarding/:path*',
        '/offline',
        '/offline.html',
        '/playlist/:path*',
        '/profile/:path*',
        '/reports/:path*',
        '/sign-in/:path*',
        '/sign-up/:path*',
        '/u/:path*',
        '/upload/:path*',
      ].map((source) => ({
        source,
        headers: [{ key: 'X-Robots-Tag', value: 'noindex, nofollow' }],
      })),
      {
        source: '/search/:path*',
        headers: [{ key: 'X-Robots-Tag', value: 'noindex, follow' }],
      },
      ...['/', '/t/:id', '/artist/:name'].map((source) => ({
        source,
        headers: [
          { key: 'Cache-Control', value: 'public, s-maxage=60, stale-while-revalidate=300' },
        ],
      })),
    ];
  },
  // docs/19 contract 2: the service worker watches same-origin /api/cover and /api/lyrics.
  async rewrites() {
    const apiRewrites = apiUrl
      ? [
          { source: '/api/cover/:id', destination: `${apiUrl}/api/cover/:id` },
          { source: '/api/lyrics/:id', destination: `${apiUrl}/api/lyrics/:id` },
          { source: '/api/:path*', destination: `${apiUrl}/api/:path*` },
        ]
      : [];
    return [{ source: '/sitemap/:id.xml', destination: '/sitemap/:id' }, ...apiRewrites];
  },
};

export default config;
