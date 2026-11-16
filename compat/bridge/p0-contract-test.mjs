import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import { resolve, extname } from 'node:path';
import { pathToFileURL } from 'node:url';
import { deflateSync } from 'node:zlib';
import { chromium } from 'playwright';

const root = resolve(import.meta.dirname, '../..');
// Public synthetic PDF: a supported page containing an intentionally unsupported
// one-bit image. Reuses the existing PDF bit-depth warning regression scenario.
const stream = (extra, data) => Buffer.concat([Buffer.from(`<< ${extra} /Length ${data.length} >>\nstream\n`), data, Buffer.from('\nendstream')]);
const objects = [
  Buffer.from('<< /Type /Catalog /Pages 2 0 R >>'),
  Buffer.from('<< /Type /Pages /Kids [3 0 R] /Count 1 /MediaBox [0 0 200 200] >>'),
  Buffer.from('<< /Type /Page /Parent 2 0 R /Resources << /XObject << /Im1 5 0 R >> >> /Contents 4 0 R >>'),
  stream('', Buffer.from('q 100 0 0 100 10 20 cm /Im1 Do Q')),
  stream('/Type /XObject /Subtype /Image /Width 1 /Height 1 /ColorSpace /DeviceGray /BitsPerComponent 1 /Filter /FlateDecode', deflateSync(Buffer.from([0]))),
];
const chunks = [Buffer.from('%PDF-1.7\n')], offsets = [];
for (const [i, body] of objects.entries()) {
  offsets.push(Buffer.concat(chunks).length);
  chunks.push(Buffer.from(`${i + 1} 0 obj\n`), body, Buffer.from('\nendobj\n'));
}
const xref = Buffer.concat(chunks).length;
chunks.push(Buffer.from(`xref\n0 6\n0000000000 65535 f \n${offsets.map(n => `${String(n).padStart(10, '0')} 00000 n \n`).join('')}trailer\n<< /Size 6 /Root 1 0 R >>\nstartxref\n${xref}\n%%EOF\n`));
const input = Buffer.concat(chunks).toString('base64');
const js = await import(pathToFileURL(resolve(root, '_build/js/debug/build/bridge/wasm/wasm.js')));
const { instance } = await WebAssembly.instantiate(await readFile(resolve(root, '_build/wasm-gc/debug/build/bridge/wasm/wasm.wasm')), { console }, { builtins: ['js-string'], importedStringConstants: '_' });
const results = [];
for (const [target, api] of [['js', js], ['wasm-gc', instance.exports]]) {
  assert.equal(typeof api.bdf_wasm_pdf, 'function');
  assert.equal(api.bdf_wasm_pdf.length, 2, `${target}: existing two-argument ABI`);
  const value = JSON.parse(api.bdf_wasm_pdf(input, ''));
  // Legacy consumer only reads existing fields; additive fields do not break it.
  const { ok, pages, bdf } = value;
  assert.equal(ok, true); assert.equal(pages, 1); assert.equal(typeof bdf, 'string');
  assert.equal(Buffer.from(bdf, 'base64').subarray(0, 3).toString(), 'bdf');
  assert.equal(typeof value.summary, 'string');
  assert.ok(value.warnings.includes('image: PDF image bit depths other than 8 are not supported yet'));
  const generic = JSON.parse(api.bdf_wasm_convert(input, 'synthetic.pdf', 'pdf'));
  assert.equal(generic.bdf, bdf); assert.equal(generic.summary, value.summary);
  assert.deepEqual(generic.warnings, value.warnings);
  const bad = JSON.parse(api.bdf_wasm_pdf(Buffer.from('%PDF-SECRET-file-body').toString('base64'), 'SECRET-password'));
  assert.equal(bad.ok, false); assert.equal(typeof bad.error, 'string');
  assert.ok(!JSON.stringify(bad).includes('SECRET'));
  results.push(value);
}
assert.deepEqual(results[0], results[1], 'JS/wasm-gc host results');
const server = createServer(async (req, res) => {
  if (req.url === '/') { res.end('<!doctype html><title>P0 contract</title>'); return; }
  try {
    const file = resolve(root, '.' + new URL(req.url, 'http://localhost').pathname);
    if (!file.startsWith(root + '/')) { res.writeHead(403).end(); return; }
    res.setHeader('content-type', extname(file) === '.js' ? 'text/javascript' : 'application/octet-stream');
    res.end(await readFile(file));
  } catch { res.writeHead(404).end(); }
});
await new Promise((ok, fail) => { server.once('error', fail); server.listen(0, '127.0.0.1', ok); });
let browser;
try {
  browser = await chromium.launch({ headless: true });
  const page = await browser.newPage();
  await page.goto(`http://127.0.0.1:${server.address().port}/`);
  const worker = await page.evaluate(async input => {
    const { bdf_create_native_converter } = await import('/_build/js/debug/build/browser/browser.js');
    const converter = bdf_create_native_converter('/_build/js/debug/build/native_converter_worker/native_converter_worker.js');
    try {
      await converter.ready;
      const bytes = Uint8Array.from(atob(input), c => c.charCodeAt(0));
      const result = await converter.convert(bytes, { name: 'synthetic.pdf', params: { unknown: 'ignored' } });
      return { summary: result.summary, warnings: result.warnings, bdf: btoa(String.fromCharCode(...new Uint8Array(result.bdf))) };
    } finally { converter.terminate(); }
  }, input);
  assert.equal(worker.bdf, results[0].bdf);
  assert.equal(worker.summary, results[0].summary);
  assert.deepEqual(worker.warnings, results[0].warnings);
  console.log('PASS: JS/wasm-gc actual two-argument PDF ABI, legacy/new consumers, nonempty warnings, generic bridge and browser Worker equivalence, safe malformed errors.');
} finally {
  await browser?.close();
  await new Promise(ok => server.close(ok));
}
