// Immutable snapshots served to the browser and used for every process run.
import { readFile, mkdtemp, writeFile, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fixtures } from './benchmark-fixtures.mjs';
import { sha256 } from './benchmark-process.mjs';

export async function snapshotInputs({ samplesDir, upstream, includeSynthetic = true }) {
  const inputs = new Map();
  for (const name of ['basic.docx','basic.pptx','basic.xlsx']) {
    const bytes = await readFile(join(samplesDir, name));
    const hash = sha256(bytes);
    if (upstream.process.inputs.find(entry => entry.name === name)?.sha256 !== hash) throw Error(`upstream input hash mismatch: ${name}`);
    inputs.set(name, { bytes, sha256: hash });
  }
  if (includeSynthetic) for (const [name, bytes] of Object.entries(fixtures())) inputs.set(name, { bytes, sha256: sha256(bytes) });
  return inputs;
}
export function verifyBrowserHashes(rows, inputs) {
  if (rows.length !== inputs.size) throw Error('browser input count mismatch');
  const seen = new Set();
  for (const row of rows) {
    if (seen.has(row.input) || inputs.get(row.input)?.sha256 !== row.sha256) throw Error(`browser input hash mismatch: ${row.input}`);
    seen.add(row.input);
  }
}
export async function stageProcessInputs(inputs) {
  const dir = await mkdtemp(join(tmpdir(), 'bdfbench-inputs-'));
  try {
    const paths = new Map();
    for (const [name, input] of inputs) { const path = join(dir, name); await writeFile(path, input.bytes); paths.set(name, {path, sha256:input.sha256}); }
    return { paths, close: () => rm(dir, {recursive:true,force:true}) };
  } catch (error) { await rm(dir,{recursive:true,force:true}); throw error; }
}
