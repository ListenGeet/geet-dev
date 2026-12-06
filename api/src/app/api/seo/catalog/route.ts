import { ok, clientIp, fail } from '@/lib/http';
import { preflight } from '@/lib/cors';
import { limited, serverError } from '@/lib/route';
import { db } from '@/lib/db';

export const dynamic = 'force-dynamic';
const PAGE_SIZE = 1000;

/** Public, indexable catalogue slugs for the web sitemap. Never returns private or removed tracks. */
export async function GET(request: Request) {
  try {
    const blocked = await limited(request, `ip:${clientIp(request)}:seo-catalog`, 120, 60);
    if (blocked) return blocked;
    const rawPage = Number(new URL(request.url).searchParams.get('page') ?? '0');
    if (!Number.isSafeInteger(rawPage) || rawPage < 0 || rawPage > 50_000) {
      return fail(request, 'invalid', 'That sitemap page is not valid.');
    }
    const { data, count, error } = await db()
      .from('tracks')
      .select('id,artist_key,created_at', { count: 'exact' })
      .eq('status', 'ready')
      .order('id')
      .range(rawPage * PAGE_SIZE, rawPage * PAGE_SIZE + PAGE_SIZE - 1);
    if (error) throw new Error(`sitemap catalogue: ${error.message}`);

    const tracks = (data ?? []).map((row) => ({ id: row.id, lastModified: row.created_at }));
    const artistDates = new Map<string, string>();
    for (const row of data ?? []) {
      if (row.artist_key && row.created_at) {
        const previous = artistDates.get(row.artist_key);
        if (!previous || row.created_at > previous) artistDates.set(row.artist_key, row.created_at);
      }
    }
    const artists = [...artistDates].map(([key, lastModified]) => ({ key, lastModified }));
    return ok(request, { count: count ?? 0, pageSize: PAGE_SIZE, tracks, artists });
  } catch (error) {
    return serverError(request, error);
  }
}

export function OPTIONS(request: Request) {
  return preflight(request);
}
