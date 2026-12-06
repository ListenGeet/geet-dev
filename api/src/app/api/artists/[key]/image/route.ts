import { db } from '@/lib/db';
import { fail, clientIp } from '@/lib/http';
import { limited, serverError } from '@/lib/route';
import { preflight } from '@/lib/cors';
import { storage } from '@/lib/storage';

export const dynamic = 'force-dynamic';
type Params = { params: Promise<{ key: string }> };

export async function GET(request: Request, { params }: Params) {
  try {
    const blocked = await limited(request, `ip:${clientIp(request)}:artist-image`, 120, 60);
    if (blocked) return blocked;
    const { key: routeKey } = await params;
    const key = decodeURIComponent(routeKey).normalize('NFKC').trim().toLocaleLowerCase('en');
    const { data, error } = await db().from('artist_images').select('image_path,version')
      .eq('artist_key', key).maybeSingle();
    if (error) throw new Error(`artist image: ${error.message}`);
    if (!data || !data.image_path.startsWith('artists/')) return fail(request, 'not_found', 'No artist image.');
    return Response.redirect(await storage().signDownload(data.image_path, 604800), 302);
  } catch (error) { return serverError(request, error); }
}

export function OPTIONS(request: Request) { return preflight(request); }
