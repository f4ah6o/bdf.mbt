// Compare BDF page counts and Viewer DOM selectors for a synthetic DOCX with
// three pages and one internal link. Requires the local JS worker builds.
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import { extname, resolve } from 'node:path';
import { chromium } from 'playwright';

const root = resolve(import.meta.dirname, '../..');
const mime = { '.js': 'text/javascript', '.mjs': 'text/javascript', '.wasm': 'application/wasm' };
const server = createServer(async (req, res) => {
  if (req.url === '/') { res.writeHead(200, { 'content-type': 'text/html' }).end('<!doctype html><title>DOCX page count</title>'); return; }
  try {
    const file = resolve(root, '.' + decodeURIComponent(new URL(req.url, 'http://localhost').pathname));
    if (!file.startsWith(root + '/')) { res.writeHead(403).end(); return; }
    const bytes = await readFile(file);
    res.writeHead(200, { 'content-type': mime[extname(file)] ?? 'application/octet-stream' }).end(bytes);
  } catch { res.writeHead(404).end(); }
});
await new Promise((done, fail) => { server.once('error', fail); server.listen(0, '127.0.0.1', done); });
const browser = await chromium.launch({ headless: true });
try {
  const page = await browser.newPage({ viewport: { width: 1200, height: 900 } });
  const errors = [];
  page.on('pageerror', error => errors.push(String(error)));
  await page.goto(`http://127.0.0.1:${server.address().port}/`);
  const result = await page.evaluate(async () => {
    const { Converter } = await import('/node_modules/@bdfkit/convert/dist/index.js');
    const { BdfDocument, BufferSource } = await import('/node_modules/@bdfkit/core/dist/index.js');
    const moon = await import('/_build/js/debug/build/browser/browser.js');
    const upstream = new Converter(new Worker('/node_modules/@bdfkit/convert/dist/worker.js', { type: 'module' }), '/node_modules/@bdfkit/convert-all/dist/converter.wasm');
    const port = moon.bdf_create_native_converter('/_build/js/debug/build/native_converter_worker/native_converter_worker.js');
    const source = new Uint8Array(await (await fetch('/compat/docx/fixtures/page-count-link.docx')).arrayBuffer());
    await Promise.all([upstream.ready, port.ready]);
    const results = {};
    try {
      for (const [name, converter] of [['upstream', upstream], ['moon', port]]) {
        const converted = await converter.convert(source, { name: 'page-count-link.docx' });
        const doc = await BdfDocument.open(new BufferSource(converted.bdf));
        const host = document.createElement('div');
        host.style.cssText = 'width:1000px;height:1200px;position:relative';
        document.body.append(host);
        const renderer = moon.bdf_render_worker_client(new Worker('/_build/js/debug/build/render_worker/render_worker.js', { type: 'module' }));
        const viewer = moon.bdf_create_viewer(host, { renderer });
        try {
          await viewer.open({ kind: 'buffer', buffer: new Uint8Array(converted.bdf).slice().buffer });
          await new Promise((done, fail) => {
            const deadline = performance.now() + 10000;
            const check = () => {
              if (viewer.stage.querySelector('a[data-bdf-page]')) done();
              else if (performance.now() > deadline) fail(new Error(name + ': text-layer link did not appear'));
              else requestAnimationFrame(check);
            };
            check();
          });
          results[name] = {
            bdfPages: doc.manifest.views[0].pages.length,
            frames: viewer.stage.querySelectorAll('div[data-bdf-page]').length,
            links: viewer.stage.querySelectorAll('a[data-bdf-page]').length,
            all: viewer.stage.querySelectorAll('[data-bdf-page]').length,
            targets: [...viewer.stage.querySelectorAll('a[data-bdf-page]')].map(a => a.getAttribute('data-bdf-page')),
          };
        } finally { viewer.destroy(); renderer.close(); host.remove(); }
      }
      return results;
    } finally { upstream.terminate(); port.terminate(); }
  });
  for (const [name, counts] of Object.entries(result)) {
    assert.equal(counts.bdfPages, 3, `${name}: BDF page count`);
    assert.equal(counts.frames, 3, `${name}: viewer page frames`);
    assert.equal(counts.links, 1, `${name}: internal link count`);
    assert.equal(counts.all, 4, `${name}: broad selector count`);
    assert.deepEqual(counts.targets, ['3'], `${name}: link targets the third page`);
    console.log(`${name}: ${JSON.stringify(counts)}`);
  }
  assert.deepEqual(errors, []);
} finally { await browser.close(); await new Promise(done => server.close(done)); }
