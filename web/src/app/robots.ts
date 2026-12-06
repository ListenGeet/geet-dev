import type { MetadataRoute } from 'next';
import { isDevSite } from '@/lib/site';

const appUrl = process.env.NEXT_PUBLIC_APP_URL;
const dev = isDevSite(appUrl);

export default async function robots(): Promise<MetadataRoute.Robots> {
  if (dev || process.env.VERCEL_ENV !== 'production') {
    return { rules: { userAgent: '*', disallow: '/' } };
  }
  return {
    rules: {
      userAgent: '*',
      allow: '/',
      disallow: [
        '/api/',
        '/sign-in/',
        '/sign-up/',
        '/profile/',
        '/settings/',
        '/chat/',
        '/friends/',
        '/jam/',
        '/j/',
        '/offline',
        '/admin/',
        '/reports/',
        '/assistant/',
        '/library/',
        '/upload/',
        '/onboarding/',
        '/?*',
        '/*?*',
      ],
    },
    sitemap: await sitemapUrls(),
    host: 'https://listengeet.com',
  };
}

async function sitemapUrls(): Promise<string[]> {
  const api = process.env.NEXT_PUBLIC_API_URL?.replace(/\/$/, '');
  if (!api) return [];
  try {
    const response = await fetch(`${api}/api/seo/catalog?page=0`, { next: { revalidate: 86_400 } });
    if (!response.ok) return [];
    const result = (await response.json()) as { count: number };
    const sitemapCount = Math.max(1, Math.ceil(result.count / 10_000));
    return Array.from(
      { length: sitemapCount },
      (_, id) => `https://listengeet.com/sitemap/${id}.xml`,
    );
  } catch {
    return [];
  }
}
