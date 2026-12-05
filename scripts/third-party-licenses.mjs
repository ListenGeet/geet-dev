import { readFile, writeFile } from 'node:fs/promises';
import { join, resolve } from 'node:path';
import prettier from 'prettier';

const root = process.cwd();
const lock = JSON.parse(await readFile(join(root, 'package-lock.json'), 'utf8'));
const rows = Object.entries(lock.packages)
  .filter(([path]) => path.startsWith('node_modules/'))
  .filter(([, metadata]) => !metadata.link)
  .map(([path, metadata]) => {
    const name = metadata.name ?? path.slice('node_modules/'.length);
    return {
      name,
      version: metadata.version ?? 'unknown',
      license: metadata.license ?? 'See package metadata',
    };
  })
  .sort((a, b) => a.name.localeCompare(b.name) || a.version.localeCompare(b.version));

const content = [
  '# Third-party licenses',
  '',
  'Generated from `package-lock.json`. Check each package license before changing or redistributing dependencies.',
  '',
  '| Package | Version | License |',
  '| --- | --- | --- |',
  ...rows.map(
    ({ name, version, license }) =>
      `| ${name} | ${version} | ${String(license).replaceAll('|', '\\|')} |`,
  ),
  '',
  '## Bundled fonts and icons',
  '',
  '- Outfit, Inter, Noto Sans Gurmukhi, and Noto Sans Devanagari: SIL Open Font License (OFL).',
  '- Phosphor Icons: MIT License.',
  '',
].join('\n');
const output = resolve(root, 'THIRD_PARTY_LICENSES.md');
const formatted = await prettier.format(content, { filepath: output });

if (process.argv.includes('--check')) {
  const current = await readFile(output, 'utf8').catch(() => '');
  if (current !== formatted) {
    process.stderr.write('THIRD_PARTY_LICENSES.md is out of date. Run npm run licenses.\n');
    process.exit(1);
  }
  process.stdout.write(`Third-party license list is current (${rows.length} packages).\n`);
} else {
  await writeFile(output, formatted);
  process.stdout.write(`Wrote third-party license list (${rows.length} packages).\n`);
}
