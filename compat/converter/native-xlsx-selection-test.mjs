// XLSX option forwarding through the actual browser worker, including open().
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import { resolve } from 'node:path';
import { chromium } from 'playwright';

const root = process.cwd();
const server = createServer(async (request, response) => {
  const pathname = new URL(request.url, 'http://localhost').pathname;
  if (pathname === '/') {
    response.setHeader('Content-Type', 'text/html');
    response.end('<!doctype html><title>XLSX selection regression</title>');
    return;
  }
  const file = resolve(root, '.' + decodeURIComponent(pathname));
  if (!file.startsWith(root + '/')) { response.writeHead(403).end(); return; }
  try {
    response.setHeader('Content-Type', file.endsWith('.js') ? 'text/javascript' : 'application/octet-stream');
    response.end(await readFile(file));
  } catch { response.writeHead(404).end(); }
});
await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
const browser = await chromium.launch({ headless: true });
try {
  const page = await browser.newPage();
  await page.goto(`http://127.0.0.1:${server.address().port}`);
  const results = await page.evaluate(async () => {
    const { bdf_create_native_converter } = await import('/_build/js/debug/build/browser/browser.js');
    const { BdfDocument, BufferSource } = await import('/node_modules/@bdfkit/core/dist/index.js');
    const data = new Uint8Array(await (await fetch('/compat/parity/fixtures/xlsx/basic.xlsx')).arrayBuffer());
    const client = bdf_create_native_converter('/_build/js/debug/build/native_converter_worker/native_converter_worker.js');
    try {
      await client.ready;
      const results = [];
      for (const method of ['convert', 'open']) {
        for (const options of [{}, {params:{hidden:'true'}}, {params:{hidden:'1'}}, {pages:'1'}, {pages:'2'}, {pages:'3,1'}, {pages:'1,1'}]) {
          const output = await client[method](data.slice(), {name:'basic.xlsx', ...options});
          const doc = await BdfDocument.open(new BufferSource(output.bdf));
          results.push({method, options, ids:doc.manifest.views.map(v => v.id), tables:(doc.manifest.tables ?? []).map(t => t.id), summary:output.summary});
        }
      }
      for (const options of [{pages:'4'}, {params:{hidden:'yes'}}]) {
        let rejected = false;
        try { await client.convert(data.slice(), {name:'basic.xlsx', ...options}); }
        catch { rejected = true; }
        results.push({rejected});
      }
      return results;
    } finally { client.terminate(); }
  });
  const expected = [['sheet1','sheet3'], ['sheet1','sheet2','sheet3'], ['sheet1','sheet2','sheet3'], ['sheet1'], ['sheet2'], ['sheet3','sheet1'], ['sheet1','sheet1']];
  for (let i=0; i<14; i++) {
    assert.deepEqual(results[i].ids, expected[i % 7]);
    assert.equal(new Set(results[i].tables).size, results[i].tables.length);
  }
  assert.ok(results[14].rejected && results[15].rejected);
  console.log('XLSX worker selection: 14 convert/open cases and 2 invalid-option cases PASS');
} finally {
  await browser.close();
  await new Promise(resolve => server.close(resolve));
}
