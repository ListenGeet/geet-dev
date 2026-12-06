import HomeScreen, { type HomeData } from './HomeScreen';
import type { Metadata } from 'next';
import { JsonLd } from '@/components/seo/JsonLd';

export const metadata: Metadata = {
  title: { absolute: 'Geet - Listen to Music Free | listengeet.com' },
  description:
    'Free music with friends. Listen together, build playlists, and save songs for offline.',
  alternates: { canonical: 'https://listengeet.com' },
};

export const revalidate = 60;

async function getHomeData(): Promise<HomeData | null> {
  const apiUrl = process.env.NEXT_PUBLIC_API_URL?.replace(/\/$/, '');
  if (!apiUrl) return null;

  try {
    const response = await fetch(`${apiUrl}/api/home`, { next: { revalidate: 60 } });
    if (!response.ok) return null;
    return (await response.json()) as HomeData;
  } catch {
    return null;
  }
}

export default async function HomePage() {
  return (
    <>
      <JsonLd
        data={{
          '@context': 'https://schema.org',
          '@graph': [
            {
              '@type': 'WebSite',
              name: 'Geet',
              url: 'https://listengeet.com',
              potentialAction: {
                '@type': 'SearchAction',
                target: 'https://listengeet.com/search?q={search_term_string}',
                'query-input': 'required name=search_term_string',
              },
            },
            {
              '@type': 'Organization',
              name: 'Geet',
              url: 'https://listengeet.com',
              logo: 'https://listengeet.com/icons/icon-512.png',
            },
          ],
        }}
      />
      <HomeScreen initialData={await getHomeData()} />
    </>
  );
}
