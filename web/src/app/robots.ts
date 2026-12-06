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
    sitemap: 'https://listengeet.com/sitemap.xml',
    host: 'https://listengeet.com',
  };
}
