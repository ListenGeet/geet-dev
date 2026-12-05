import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { join } from 'node:path';
import { createClient } from '@supabase/supabase-js';

const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
const key = process.env.SUPABASE_SERVICE_ROLE_KEY;
if (!url || !key)
  throw new Error('NEXT_PUBLIC_SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY are required');

const client = createClient(url, key, { auth: { persistSession: false, autoRefreshToken: false } });
const tables = [
  ['tracks', ['id']],
  ['track_files', ['track_id', 'kind']],
  ['track_lyrics', ['track_id']],
  ['promos', ['id']],
];
const directory = join(
  process.cwd(),
  'backups',
  `geet-${new Date().toISOString().replaceAll(':', '-')}`,
);
await mkdir(directory, { recursive: true });

for (const [table, keyColumn] of tables) {
  const rows = [];
  for (let start = 0; ; start += 1000) {
    let query = client.from(table).select('*');
    for (const column of keyColumn) query = query.order(column);
    const { data, error } = await query.range(start, start + 999);
    if (error) throw new Error(`Backup export failed for ${table}: ${error.message}`);
    rows.push(...(data ?? []));
    if (!data || data.length < 1000) break;
  }
  await writeFile(join(directory, `${table}.json`), `${JSON.stringify(rows)}\n`, { flag: 'wx' });
  process.stdout.write(`${table}: ${rows.length} rows exported\n`);
}

const trackRows = JSON.parse(await readFile(join(directory, 'tracks.json'), 'utf8'));
const owners = new Map();
for (const track of trackRows) {
  if (track.uploader_id) owners.set(track.uploader_id, 'uploader');
  if (track.removed_by) owners.set(track.removed_by, 'admin');
}
const profileReferences = [...owners].map(([id, role]) => ({ id, role }));
await writeFile(join(directory, 'profiles.json'), `${JSON.stringify(profileReferences)}\n`, {
  flag: 'wx',
});
process.stdout.write(`profiles: ${profileReferences.length} ID-only references exported\n`);

await writeFile(
  join(directory, 'manifest.json'),
  `${JSON.stringify(
    {
      format: 1,
      createdAt: new Date().toISOString(),
      tables: ['profiles', ...tables.map(([name]) => name)],
    },
    null,
    2,
  )}\n`,
  { flag: 'wx' },
);
process.stdout.write(
  'Backup export complete. Encrypt the directory before storing or transferring it.\n',
);
