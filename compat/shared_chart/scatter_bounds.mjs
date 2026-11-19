// Read-only acceptance probe for trusted, generated scatter boundary inputs.
import { createHash } from 'node:crypto';
import { lstat, mkdir, readFile, writeFile } from 'node:fs/promises';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const [candidatePath, basePath, input, out] = process.argv.slice(2);
if (!out) {
  throw new Error('usage: scatter_bounds.mjs CANDIDATE BASE INPUT_DIR NEW_OUTPUT_DIR');
}
const candidate = await import(pathToFileURL(resolve(candidatePath)).href);
const base = await import(pathToFileURL(resolve(basePath)).href);
const cases = JSON.parse(await readFile(resolve(input, 'cases.json'), 'utf8'));
const expectedNames = ['limit', 'above-limit', 'unix-ms'].flatMap(variant =>
  ['.pptx', '.xlsx', '-sheet.xlsx'].map(suffix => `${variant}-scatter-numeric${suffix}`));
if (cases.length !== expectedNames.length
    || !expectedNames.every(name => cases.some(item =>
      item.name === name && item.legacy === !name.startsWith('limit-')))) {
  throw new Error('invalid scatter bounds fixture inventory');
}
await mkdir(out);

const digest = bytes => createHash('sha256').update(bytes).digest('hex');
const results = [];
for (const { name, legacy } of cases) {
  const format = name.slice(name.lastIndexOf('.') + 1);
  const path = resolve(input, name);
  const info = await lstat(path);
  if (!info.isFile() || info.size > 16 * 1024 * 1024) {
    throw new Error('regular input at most 16 MiB required');
  }
  const bytes = await readFile(path);
  const expected = Buffer.from(base[`convert_${format}`](new Uint8Array(bytes)));
  const actual = Buffer.from(candidate[`convert_${format}`](new Uint8Array(bytes)));
  if (actual.length > 32 * 1024 * 1024) throw new Error('output byte bound');
  await writeFile(resolve(out, `${name}.bdf`), actual, { flag: 'wx' });
  const matchesLegacy = expected.equals(actual);
  results.push({ name, legacy, matchesLegacy, inputSha256: digest(bytes),
    baseSha256: digest(expected), outputSha256: digest(actual) });
}
await writeFile(resolve(out, 'results.json'), JSON.stringify(results, null, 2) + '\n', { flag: 'wx' });
if (results.some(result => result.legacy !== result.matchesLegacy)) process.exitCode = 1;
