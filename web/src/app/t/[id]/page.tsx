import type { Metadata } from 'next';
import { notFound } from 'next/navigation';
import { TrackSharePage } from './TrackSharePage';
import type { Track } from '@/components/player/types';
import { JsonLd } from '@/components/seo/JsonLd';
import Link from 'next/link';

function shortMeta(value: string, max: number) {
  return value.length <= max ? value : `${value.slice(0, max - 1).trimEnd()}…`;
}

function durationIso(durationMs: number) {
  const seconds = Math.floor(durationMs / 1000);
  const hours = Math.floor(seconds / 3600);
  const minutes = Math.floor((seconds % 3600) / 60);
  const remainder = seconds % 60;
  return `PT${hours ? `${hours}H` : ''}${minutes ? `${minutes}M` : ''}${remainder}S`;
}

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
      title: { absolute: shortMeta(`${track.title} by ${track.artist} - Listen on Geet`, 60) },
      description: shortMeta(`Listen to ${track.title} by ${track.artist} on Geet.`, 155),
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
  const track = result && 'track' in result ? result.track : null;
  return (
    <>
      {track ? (
        <JsonLd
          data={{
            '@context': 'https://schema.org',
            '@type': 'MusicRecording',
            name: track.title,
            byArtist: { '@type': 'MusicGroup', name: track.artist },
            ...(track.album ? { inAlbum: { '@type': 'MusicAlbum', name: track.album } } : {}),
            ...(track.durationMs ? { duration: durationIso(track.durationMs) } : {}),
            url: `https://listengeet.com/t/${encodeURIComponent(track.id)}`,
          }}
        />
      ) : null}
      {track ? (
        <JsonLd
          data={{
            '@context': 'https://schema.org',
            '@type': 'BreadcrumbList',
            itemListElement: [
              { '@type': 'ListItem', position: 1, name: 'Home', item: 'https://listengeet.com' },
              {
                '@type': 'ListItem',
                position: 2,
                name: track.title,
                item: `https://listengeet.com/t/${encodeURIComponent(track.id)}`,
              },
            ],
          }}
        />
      ) : null}
      {track ? (
        <nav className="seo-breadcrumbs" aria-label="Breadcrumb">
          <ol>
            <li>
              <Link href="/">Home</Link>
            </li>
            <li aria-current="page">{track.title}</li>
          </ol>
        </nav>
      ) : null}
      <TrackSharePage id={id} initialTrack={track} />
    </>
  );
}
