// Synthetic-only independent geometry oracle and explicitly separated controls.
import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { readFile, writeFile, mkdir } from 'node:fs/promises';
import { resolve, extname } from 'node:path';
import { spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { chromium } from 'playwright';
const root = resolve(import.meta.dirname, '../../..');
const output = resolve(root, '_scratch/dxf-polyface-probe');
await mkdir(output, { recursive: true });
const generated = spawnSync('python3', ['compat/dxf/polyface/generate.py', resolve(output, 'inputs')],
  { cwd: root, encoding: 'utf8', timeout: 10000 });
assert.equal(generated.status, 0, generated.stderr);
const inputs = JSON.parse(await readFile(resolve(output, 'inputs/inputs.json')));
assert.equal(inputs.length, 16);
const data = await Promise.all(inputs.map(async ([name, path]) => {
  const bytes = await readFile(path);
  assert.ok(bytes.length < 4096, 'only small generated inputs');
  return { name, data: Array.from(bytes) };
}));
const expected = JSON.parse(await readFile(resolve(root, 'compat/dxf/polyface/expected.json')));
const wasm = await readFile(resolve(root, 'node_modules/@bdfkit/convert-all/dist/converter.wasm'));
assert.equal(createHash('sha256').update(wasm).digest('hex'),
  '6ec4ad1693bd5a51c5036a03826b290d0b42ac907e3d04bda525fbb68569ece5');
const server = createServer(async (req, res) => {
  try {
    const path = new URL(req.url, 'http://local').pathname;
    if (path === '/') { res.setHeader('content-type', 'text/html'); res.end('<!doctype html>'); return; }
    if (!(path.startsWith('/node_modules/@bdfkit/') || path.startsWith('/_build/js/debug/build/'))) throw Error();
    const file = resolve(root, '.' + path);
    if (!file.startsWith(root + '/')) throw Error();
    res.setHeader('content-type', { '.js': 'text/javascript', '.wasm': 'application/wasm' }[extname(file)] ?? 'application/octet-stream');
    res.end(await readFile(file));
  } catch { res.writeHead(404).end(); }
});
await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
const browser = await chromium.launch({ headless: true });
let timer;
try {
  const page = await browser.newPage();
  await page.goto('http://127.0.0.1:' + server.address().port);
  const results = await Promise.race([
    page.evaluate(async inputs => {
      const { Converter } = await import('/node_modules/@bdfkit/convert/dist/index.js');
      const { BdfDocument, BufferSource, decodeObject, walk } = await import('/node_modules/@bdfkit/core/dist/index.js');
      const { bdf_create_native_converter } = await import('/_build/js/debug/build/browser/browser.js');
      const results = [];
      for (const input of inputs) {
        const result = { name: input.name };
        // A fresh upstream per input isolates the known signed-min WASM trap.
        for (const side of ['upstream', 'candidate']) {
          const converter = side === 'upstream'
            ? new Converter(new Worker('/node_modules/@bdfkit/convert/dist/worker.js', { type: 'module' }), '/node_modules/@bdfkit/convert-all/dist/converter.wasm')
            : bdf_create_native_converter('/_build/js/debug/build/native_converter_worker/native_converter_worker.js');
          try {
            await converter.ready;
            const converted = await converter.convert(Uint8Array.from(input.data), { name: input.name + '.dxf' });
            const doc = await BdfDocument.open(new BufferSource(converted.bdf));
            const geometry = { paths: [], strokeColors: [] };
            for (const part of doc.manifest.parts) if (part.t === 'obj') {
              const object = decodeObject(await doc.part(part.h));
              for (const path of object.paths) geometry.paths.push({ verbs: Array.from(path.inline.verbs), args: Array.from(path.inline.args) });
              walk(object, new Proxy({}, { get: (_, op) => (...args) => { if (op === 'strokeColor') geometry.strokeColors.push(args); } }));
            }
            result[side] = geometry;
          } catch (error) { result[side] = { error: String(error) }; }
          finally { converter.terminate(); }
        }
        results.push(result);
      }
      return results;
    }, data),
    new Promise((_, reject) => { timer = setTimeout(() => reject(Error('180s probe deadline')), 180000); }),
  ]);
  let exact = 0;
  const known = new Set(['ordinary-closed', 'ordinary-bulge']);
  for (const result of results) {
    const oracle = expected[result.name];
    assert.deepEqual(result.candidate, oracle.candidate, result.name + ' candidate regression');
    assert.ok(result.candidate.paths.every(path => path.args.every(Number.isFinite)), result.name + ' finite geometry');
    if (result.name === 'signed-min') {
      assert.match(result.upstream.error ?? '', /unreachable/, 'known upstream trap, NOT parity pass');
    } else {
      assert.deepEqual(result.upstream, oracle.upstream, result.name + ' fixed oracle');
      if (!known.has(result.name)) { assert.deepEqual(result.candidate, result.upstream, result.name + ' exact paths/colors'); exact++; }
      else assert.notDeepEqual(result.candidate.paths, result.upstream.paths, result.name + ' known ordinary-path difference');
    }
  }
  assert.equal(exact, 13);
  await writeFile(resolve(output, 'verification.json'), JSON.stringify(results, null, 2));
  console.log('Polyface: 13 exact geometry/color cases; 2 unchanged ordinary differences; 1 upstream trap with safe candidate (not parity PASS)');
} finally {
  clearTimeout(timer);
  await browser.close();
  await new Promise(resolve => server.close(resolve));
}
