import { createHash } from 'node:crypto';
import { preflight } from '@/lib/cors';
import { fail, ok, readJson } from '@/lib/http';
import { storage } from '@/lib/storage';
import { withUser } from '@/lib/route';
import { db } from '@/lib/db';

export const dynamic = 'force-dynamic';
const contentTypes: Record<string, string> = {
  'image/jpeg': 'jpg',
  'image/png': 'png',
  'image/webp': 'webp',
};

export const POST = withUser(async (request) => {
  const parsed = await readJson(request);
  if ('response' in parsed) return parsed.response;
  const body = parsed.body as { artist?: unknown; contentType?: unknown; size?: unknown };
  if (typeof body.artist !== 'string' || !body.artist.trim() || body.artist.length > 120)
    return fail(request, 'invalid', 'Choose a valid artist.');
  if (typeof body.contentType !== 'string' || !contentTypes[body.contentType])
    return fail(request, 'invalid', 'Use a JPG, PNG or WebP image.');
  if (typeof body.size !== 'number' || body.size < 1 || body.size > 2 * 1024 * 1024)
    return fail(request, 'invalid', 'Artist images must be 2 MB or smaller.');
  const name = body.artist.trim().normalize('NFKC');
  const key = name.toLocaleLowerCase('en');
  const safe = createHash('sha256').update(key).digest('hex');
  const imagePath = `artists/${safe}.${contentTypes[body.contentType]}`;
  const { data: existing, error: lookupError } = await db()
    .from('artist_images').select('version').eq('artist_key', key).maybeSingle();
  if (lookupError) throw new Error(`artist image lookup: ${lookupError.message}`);
  const version = Number(existing?.version ?? 0) + 1;
  const { error } = await db().from('artist_images').upsert({
    artist_key: key, image_path: imagePath, version, updated_at: new Date().toISOString(),
  });
  if (error) throw new Error(`artist image save: ${error.message}`);
  const grant = await storage().signUpload(imagePath, body.contentType, 900);
  return ok(request, { artistKey: key, imagePath, version, ...grant });
}, { admin: true });

export function OPTIONS(request: Request) { return preflight(request); }
