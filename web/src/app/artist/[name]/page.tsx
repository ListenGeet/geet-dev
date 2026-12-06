import type { Metadata } from 'next';
import { notFound } from 'next/navigation';
import { ArtistPage } from './ArtistPage';
import type { Track } from '@/components/player/types';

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
  if (!result || !('artist' in result))
    return { title: 'Artist', robots: { index: false, follow: false } };
  const { artist } = result;
  return {
    title: `${artist.name} - Songs & Albums | Geet`,
    description: `Listen to ${artist.name} on Geet.`,
    alternates: { canonical: `https://listengeet.com/artist/${encodeURIComponent(key)}` },
  };
}

export default async function Page({ params }: { params: Promise<{ name: string }> }) {
  const { name } = await params;
  const key = decodeURIComponent(name);
  const result = await getArtist(key);
  if (result && 'status' in result && result.status === 404) notFound();
  return (
    <ArtistPage artistKey={key} initialData={result && 'artist' in result ? result.artist : null} />
  );
}
