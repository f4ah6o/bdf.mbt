// Synthetic-only real Worker text oracle. No external documents or network fetch.
import assert from 'node:assert/strict';
import { readFileSync, mkdirSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';

const root = resolve(import.meta.dirname, '../../..');
const output = resolve(root, '_scratch/dxf-string-probe');
mkdirSync(output, { recursive: true });
function run(command, args, env = process.env) {
  const result = spawnSync(command, args, {
    cwd: root, env, encoding: 'utf8', timeout: 120_000,
    maxBuffer: 4 * 1024 * 1024,
  });
  assert.equal(result.error, undefined, String(result.error));
  assert.equal(result.status, 0, result.stdout + result.stderr);
  return result.stdout;
}
const wasm = readFileSync(resolve(root, 'node_modules/@bdfkit/convert-all/dist/converter.wasm'));
assert.equal(createHash('sha256').update(wasm).digest('hex'),
  '6ec4ad1693bd5a51c5036a03826b290d0b42ac907e3d04bda525fbb68569ece5');
run('python3', ['compat/dxf/string-tags/generate.py', resolve(output, 'inputs')]);
const inputs = JSON.parse(readFileSync(resolve(output, 'inputs/inputs.json')));
const expected = JSON.parse(readFileSync(resolve(root, 'compat/dxf/string-tags/upstream-text.json')));
assert.equal(inputs.length, 20);
const results = [];
for (let start = 0; start < inputs.length; start += 10) {
  const batch = inputs.slice(start, start + 10);
  const destination = resolve(output, `results-${start / 10}`);
  const log = run(process.execPath, ['compat/dxf/investigation/compare.mjs'], {
    ...process.env, DXF_INPUTS_JSON: JSON.stringify(batch),
    DXF_OUTPUT_DIR: destination, DXF_FONT_FILE: '',
  });
  writeFileSync(resolve(output, `batch-${start / 10}.log`), log);
  for (const [name] of batch) {
    const result = JSON.parse(readFileSync(resolve(destination, `${name}.json`)));
    const upstream = result.upstream.text.map(run => run.text).join('');
    const candidate = result.moon.text.map(run => run.text).join('');
    // No trim, replacement, whitespace folding or Unicode normalization.
    assert.equal(upstream, expected[name], `${name}: pinned upstream changed`);
    assert.equal(candidate, upstream, `${name}: exact codepoint mismatch`);
    results.push({ name, exact: true });
  }
}
writeFileSync(resolve(output, 'verification.json'), JSON.stringify(results, null, 2));
console.log(`DXF string tags: ${results.length}/${inputs.length} exact text comparisons PASS`);
