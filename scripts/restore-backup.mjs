import { readFile, readdir } from 'node:fs/promises';
import { join, resolve } from 'node:path';
import { createClient } from '@supabase/supabase-js';

const url = process.env.RESTORE_SUPABASE_URL;
const key = process.env.RESTORE_SUPABASE_SERVICE_ROLE_KEY;
const source = process.env.BACKUP_DIRECTORY;
if (!url || !key || !source)
  throw new Error(
    'Set RESTORE_SUPABASE_URL, RESTORE_SUPABASE_SERVICE_ROLE_KEY, and BACKUP_DIRECTORY.',
  );

const directory = resolve(source);
const files = await readdir(directory);
if (!files.includes('manifest.json')) throw new Error('Backup manifest is missing.');
const manifest = JSON.parse(await readFile(join(directory, 'manifest.json'), 'utf8'));
if (manifest.format !== 1 || !Array.isArray(manifest.tables))
  throw new Error('Unsupported backup format.');

const client = createClient(url, key, { auth: { persistSession: false, autoRefreshToken: false } });
for (const table of ['profiles', 'tracks', 'track_files', 'track_lyrics', 'promos']) {
  if (!manifest.tables.includes(table)) continue;
  const rows = JSON.parse(await readFile(join(directory, `${table}.json`), 'utf8'));
  if (!Array.isArray(rows)) throw new Error(`Invalid ${table} export.`);
  const conflict =
    table === 'track_files' ? 'track_id,kind' : table === 'track_lyrics' ? 'track_id' : 'id';
  for (let start = 0; start < rows.length; start += 500) {
    const { error } = await client
      .from(table)
      .upsert(rows.slice(start, start + 500), { onConflict: conflict });
    if (error) throw new Error(`Restore failed for ${table}: ${error.message}`);
  }
  process.stdout.write(`${table}: ${rows.length} rows restored\n`);
}
process.stdout.write(
  'Restore complete. Verify object storage separately; backups contain catalogue metadata only.\n',
);
