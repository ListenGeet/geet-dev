import {
  getSeoCatalogPage,
  SEO_SITE,
  SEO_SITEMAP_PAGE_SIZE,
  SEO_SITEMAP_SHARD_SIZE,
  xmlEscape,
  xmlResponse,
} from '@/lib/seo-sitemap';

export const revalidate = 86_400;

export async function GET(_request: Request, { params }: { params: Promise<{ id: string }> }) {
  try {
    const { count } = await getSeoCatalogPage(0);
    const shard = Number((await params).id);
    if (!Number.isSafeInteger(shard) || shard < 0 || shard * SEO_SITEMAP_SHARD_SIZE > count)
      return new Response('Not found', { status: 404 });

    const firstPage = Math.floor((shard * SEO_SITEMAP_SHARD_SIZE) / SEO_SITEMAP_PAGE_SIZE);
    const lastPage = Math.min(
      Math.ceil(Math.min(count, (shard + 1) * SEO_SITEMAP_SHARD_SIZE) / SEO_SITEMAP_PAGE_SIZE),
      firstPage + SEO_SITEMAP_SHARD_SIZE / SEO_SITEMAP_PAGE_SIZE,
    );
    const pages = await Promise.all(
      Array.from({ length: lastPage - firstPage }, (_, offset) =>
        getSeoCatalogPage(firstPage + offset),
      ),
    );
    const entries: string[] = [];
    if (shard === 0) {
      for (const [path, frequency, priority] of [
        ['', 'daily', '1'],
        ['/terms', 'yearly', '0.3'],
        ['/privacy', 'yearly', '0.3'],
        ['/copyright', 'yearly', '0.3'],
      ]) {
        entries.push(
          `<url><loc>${xmlEscape(`${SEO_SITE}${path}`)}</loc><changefreq>${frequency}</changefreq><priority>${priority}</priority></url>`,
        );
      }
    }
    const artistDates = new Map<string, string>();
    for (const page of pages) {
      const pageLastModified = page.tracks.reduce(
        (latest, track) => (track.lastModified > latest ? track.lastModified : latest),
        '',
      );
      for (const track of page.tracks) {
        entries.push(
          `<url><loc>${xmlEscape(`${SEO_SITE}/t/${encodeURIComponent(track.id)}`)}</loc><lastmod>${xmlEscape(track.lastModified)}</lastmod><changefreq>weekly</changefreq><priority>0.7</priority></url>`,
        );
      }
      for (const artist of page.artists) {
        const key = typeof artist === 'string' ? artist : artist.key;
        const lastModified =
          typeof artist === 'string' ? pageLastModified : artist.lastModified || pageLastModified;
        if (!key || !lastModified) continue;
        const previous = artistDates.get(key);
        if (!previous || lastModified > previous) artistDates.set(key, lastModified);
      }
    }
    for (const [artist, lastModified] of artistDates) {
      entries.push(
        `<url><loc>${xmlEscape(`${SEO_SITE}/artist/${encodeURIComponent(artist)}`)}</loc><lastmod>${xmlEscape(lastModified)}</lastmod><changefreq>weekly</changefreq><priority>0.6</priority></url>`,
      );
    }
    return xmlResponse(
      `<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">${entries.join('')}</urlset>`,
    );
  } catch {
    return new Response('Sitemap temporarily unavailable', { status: 503 });
  }
}
