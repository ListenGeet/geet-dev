import {
  getSeoCatalogPage,
  SEO_SITE,
  SEO_SITEMAP_SHARD_SIZE,
  xmlEscape,
  xmlResponse,
} from '@/lib/seo-sitemap';

export const revalidate = 86_400;

export async function GET() {
  try {
    const { count } = await getSeoCatalogPage(0);
    const shards = Math.max(1, Math.ceil(count / SEO_SITEMAP_SHARD_SIZE));
    const entries = Array.from(
      { length: shards },
      (_, id) => `<sitemap><loc>${xmlEscape(`${SEO_SITE}/sitemap/${id}.xml`)}</loc></sitemap>`,
    );
    return xmlResponse(
      `<sitemapindex xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">${entries.join('')}</sitemapindex>`,
    );
  } catch {
    return new Response('Sitemap temporarily unavailable', { status: 503 });
  }
}
