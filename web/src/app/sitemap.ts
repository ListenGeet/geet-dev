import type { MetadataRoute } from 'next';
import { isDevSite } from '@/lib/site';

const SITE = 'https://listengeet.com';
const PAGE_SIZE = 1000;
const CHUNK_SIZE = 10_000;
export const revalidate = 86_400;

type CatalogPage = {
  count: number;
  tracks: { id: string; lastModified: string }[];
  artists: { key: string; lastModified: string }[];
};

async function getCatalogPage(page: number): Promise<CatalogPage> {
  const api = process.env.NEXT_PUBLIC_API_URL?.replace(/\/$/, '');
  if (!api) return { count: 0, tracks: [], artists: [] };
  const response = await fetch(`${api}/api/seo/catalog?page=${page}`, {
    next: { revalidate },
  });
  if (!response.ok) throw new Error(`Sitemap catalogue request failed (${response.status}).`);
  return (await response.json()) as CatalogPage;
}

export async function generateSitemaps() {
  if (isDevSite(process.env.NEXT_PUBLIC_APP_URL)) return [];
  const { count } = await getCatalogPage(0);
  return Array.from({ length: Math.max(1, Math.ceil(count / CHUNK_SIZE)) }, (_, id) => ({
    id: String(id),
  }));
}

export default async function sitemap({
  id,
}: {
  id: Promise<string>;
}): Promise<MetadataRoute.Sitemap> {
  if (isDevSite(process.env.NEXT_PUBLIC_APP_URL)) return [];
  const { count } = await getCatalogPage(0);
  const shard = Number(await id);
  if (!Number.isSafeInteger(shard) || shard < 0 || shard * CHUNK_SIZE >= count) return [];

  const firstPage = Math.floor((shard * CHUNK_SIZE) / PAGE_SIZE);
  const lastPage = Math.min(
    Math.ceil(Math.min(count, (shard + 1) * CHUNK_SIZE) / PAGE_SIZE),
    firstPage + CHUNK_SIZE / PAGE_SIZE,
  );
  const pages = await Promise.all(
    Array.from({ length: lastPage - firstPage }, (_, offset) => getCatalogPage(firstPage + offset)),
  );
  const urls: MetadataRoute.Sitemap = [
    { url: SITE, changeFrequency: 'daily', priority: 1 },
    { url: `${SITE}/terms`, changeFrequency: 'yearly', priority: 0.3 },
    { url: `${SITE}/privacy`, changeFrequency: 'yearly', priority: 0.3 },
    { url: `${SITE}/copyright`, changeFrequency: 'yearly', priority: 0.3 },
  ];
  const artistDates = new Map<string, string>();
  for (const page of pages) {
    urls.push(
      ...page.tracks.map((track) => ({
        url: `${SITE}/t/${encodeURIComponent(track.id)}`,
        lastModified: track.lastModified,
        changeFrequency: 'weekly' as const,
        priority: 0.7,
      })),
    );
    for (const artist of page.artists) {
      const previous = artistDates.get(artist.key);
      if (!previous || artist.lastModified > previous)
        artistDates.set(artist.key, artist.lastModified);
    }
  }
  urls.push(
    ...[...artistDates].map(([artist, lastModified]) => ({
      url: `${SITE}/artist/${encodeURIComponent(artist)}`,
      lastModified,
      changeFrequency: 'weekly' as const,
      priority: 0.6,
    })),
  );
  return urls;
}
