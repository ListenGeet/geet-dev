import type { Metadata } from 'next';
import { notFound } from 'next/navigation';
import { ArtistPage } from './ArtistPage';
import type { Track } from '@/components/player/types';
import { JsonLd } from '@/components/seo/JsonLd';
import Link from 'next/link';

function shortMeta(value: string, max: number) {
  return value.length <= max ? value : `${value.slice(0, max - 1).trimEnd()}…`;
}

type ArtistData = { name: string; imageUrl?: string | null; tracks: Track[] };

async function getArtist(key: string): Promise<{ artist: ArtistData } | { status: number } | null> {
  const api = process.env.NEXT_PUBLIC_API_URL?.replace(/\/$/, '');
  if (!api) return null;
  const response = await fetch(`${api}/api/artists/${encodeURIComponent(key)}`, {
    next: { revalidate: 300 },
  }).catch(() => null);
  if (!response) return null;
  if (!response.ok) return { status: response.status };
  return { artist: (await response.json()) as ArtistData };
}

export async function generateMetadata({
  params,
}: {
  params: Promise<{ name: string }>;
}): Promise<Metadata> {
  const { name } = await params;
  const key = decodeURIComponent(name);
  const result = await getArtist(key);
  if (!result || !('artist' in result) || result.artist.tracks.length === 0)
    return { title: 'Artist', robots: { index: false, follow: false } };
  const { artist } = result;
  return {
    title: { absolute: shortMeta(`${artist.name} - Songs & Albums | Geet`, 60) },
    description: shortMeta(`Listen to ${artist.name}'s songs on Geet.`, 155),
    alternates: { canonical: `https://listengeet.com/artist/${encodeURIComponent(key)}` },
  };
}

export default async function Page({ params }: { params: Promise<{ name: string }> }) {
  const { name } = await params;
  const key = decodeURIComponent(name);
  const result = await getArtist(key);
  if (result && 'status' in result && result.status === 404) notFound();
  const artist = result && 'artist' in result ? result.artist : null;
  if (artist && artist.tracks.length === 0) notFound();
  return (
    <>
      {artist ? (
        <JsonLd
          data={{
            '@context': 'https://schema.org',
            '@type': 'MusicGroup',
            name: artist.name,
            url: `https://listengeet.com/artist/${encodeURIComponent(key)}`,
          }}
        />
      ) : null}
      {artist ? (
        <JsonLd
          data={{
            '@context': 'https://schema.org',
            '@type': 'BreadcrumbList',
            itemListElement: [
              { '@type': 'ListItem', position: 1, name: 'Home', item: 'https://listengeet.com' },
              {
                '@type': 'ListItem',
                position: 2,
                name: artist.name,
                item: `https://listengeet.com/artist/${encodeURIComponent(key)}`,
              },
            ],
          }}
        />
      ) : null}
      {artist ? (
        <nav className="seo-breadcrumbs" aria-label="Breadcrumb">
          <ol>
            <li>
              <Link href="/">Home</Link>
            </li>
            <li aria-current="page">{artist.name}</li>
          </ol>
        </nav>
      ) : null}
      <ArtistPage artistKey={key} initialData={artist} />
    </>
  );
}
