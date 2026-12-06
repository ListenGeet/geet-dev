import type { Metadata } from 'next';
import { notFound } from 'next/navigation';
import { TrackSharePage } from './TrackSharePage';
import type { Track } from '@/components/player/types';

type Params = { params: Promise<{ id: string }> };

async function getTrack(id: string): Promise<{ track: Track } | { status: number } | null> {
  const base = process.env.NEXT_PUBLIC_API_URL?.replace(/\/$/, '');
  if (!base) return null;
  const response = await fetch(`${base}/api/tracks/${encodeURIComponent(id)}`, {
    next: { revalidate: 300 },
  }).catch(() => null);
  if (!response) return null;
  if (!response.ok) return { status: response.status };
  const payload = (await response.json()) as { track: Track };
  return { track: payload.track };
}

export async function generateMetadata({ params }: Params): Promise<Metadata> {
  const { id } = await params;
  try {
    const result = await getTrack(id);
    if (!result || !('track' in result))
      return { title: 'Song', robots: { index: false, follow: false } };
    const { track } = result;
    return {
      title: `${track.title} by ${track.artist} - Listen on Geet`,
      description: `Listen to ${track.title} by ${track.artist} on Geet.`,
      alternates: { canonical: `https://listengeet.com/t/${encodeURIComponent(id)}` },
      openGraph: {
        title: track.title,
        description: track.artist,
        siteName: 'Geet',
        type: 'music.song',
        images: [`/t/${id}/opengraph-image`],
      },
      twitter: { card: 'summary_large_image', images: [`/t/${id}/opengraph-image`] },
    };
  } catch {
    return {
      title: 'Song',
      robots: { index: false, follow: false },
      openGraph: { images: ['/og/geet-default.jpg'] },
    };
  }
}

export default async function Page({ params }: Params) {
  const { id } = await params;
  const result = await getTrack(id);
  if (result && 'status' in result && [404, 410].includes(result.status)) notFound();
  return (
    <TrackSharePage id={id} initialTrack={result && 'track' in result ? result.track : null} />
  );
}
