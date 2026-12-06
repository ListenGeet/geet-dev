export const SEO_SITE = 'https://listengeet.com';
export const SEO_SITEMAP_PAGE_SIZE = 1000;
export const SEO_SITEMAP_SHARD_SIZE = 10_000;
export const SEO_SITEMAP_REVALIDATE = 86_400;

export type SeoCatalogPage = {
  count: number;
  tracks: { id: string; lastModified: string }[];
  artists: (string | { key: string; lastModified: string })[];
};

export async function getSeoCatalogPage(page: number): Promise<SeoCatalogPage> {
  const api = process.env.NEXT_PUBLIC_API_URL?.replace(/\/$/, '');
  if (!api) return { count: 0, tracks: [], artists: [] };
  const response = await fetch(`${api}/api/seo/catalog?page=${page}`, {
    next: { revalidate: SEO_SITEMAP_REVALIDATE },
  });
  if (!response.ok) throw new Error(`Sitemap catalogue request failed (${response.status}).`);
  return (await response.json()) as SeoCatalogPage;
}

export function xmlEscape(value: string) {
  return value
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&apos;');
}

export function xmlResponse(body: string) {
  return new Response(`<?xml version="1.0" encoding="UTF-8"?>\n${body}`, {
    headers: {
      'Content-Type': 'application/xml; charset=utf-8',
      'Cache-Control': 'public, s-maxage=86400, stale-while-revalidate=604800',
    },
  });
}
