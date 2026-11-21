// Verify browser PNG output against the layout cases in upstream thumbnail/thumbnail_test.go.
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { resolve } from 'node:path';
import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { chromium } from 'playwright';
import { PNG } from 'pngjs';

const root = resolve(import.meta.dirname, '../..');
const upstream = resolve(process.argv[2] ?? resolve(root, '.upstream'));
const pin = 'a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22';
assert.equal(execFileSync('git', ['-C', upstream, 'rev-parse', 'HEAD'], { encoding: 'utf8' }).trim(), pin);
const workerBuild = new Map([
  ['/browser.js', '_build/pages/browser.js'],
  ['/render_worker.js', '_build/pages/render_worker.js'],
]);
const server = createServer(async (req, res) => {
  if (req.url === '/') {
    res.writeHead(200, {'Content-Type': 'text/html'}).end('<!doctype html><title>Thumbnail acceptance</title>');
    return;
  }
  const path = workerBuild.get(req.url);
  if (!path) return res.writeHead(404).end();
  try {
    const content = await readFile(resolve(root, path));
    res.writeHead(200, {'Content-Type': 'text/javascript'}).end(content);
  } catch {
    res.writeHead(404).end();
  }
});
await new Promise((ready, reject) => {
  server.once('error', reject);
  server.listen(0, '127.0.0.1', ready);
});
let browser;
try {
  browser = await chromium.launch({
    headless: true,
    ...(process.env.BDF_CHROMIUM ? { executablePath: process.env.BDF_CHROMIUM } : {}),
  });
  const page = await browser.newPage();
  await page.goto('http://127.0.0.1:' + server.address().port);
  for (const [name, mode, expectedHeight] of [
    ['docx/basic', 'crop', 256],
    ['pptx/basic', 'fit', 192],
    ['pdf/chrome-slides', 'fit', 144],
    ['pdf/chrome-doc', 'crop', 256],
    ['xlsx/basic', 'crop', 256],
    ['markdown/basic', 'crop', 256],
  ]) {
    const base64 = (await readFile(resolve(upstream, 'testdata', name + '.bdf'))).toString('base64');
    const thumbnails = await page.evaluate(async encoded => {
      const {bdf_make_thumbnails} = await import('/browser.js');
      const bytes = Uint8Array.from(atob(encoded), char => char.charCodeAt(0));
      const entries = await bdf_make_thumbnails(bytes, '/render_worker.js', {});
      return Promise.all(entries.map(async result => ({
        size: result.size, mode: result.mode, width: result.width, height: result.height,
        png: Array.from(new Uint8Array(await result.blob.arrayBuffer())),
      })));
    }, base64);
    assert.deepEqual(thumbnails.map(t => t.size), [96, 160, 256, 480]);
    assert.deepEqual(thumbnails.map(t => t.mode), Array(4).fill(mode));
    for (const t of thumbnails) {
      assert.equal(t.width, t.size, name);
      assert.equal(t.height, Math.round(t.size * expectedHeight / 256), name);
      const png = PNG.sync.read(Buffer.from(t.png));
      assert.deepEqual([png.width, png.height], [t.width, t.height], name);
      assert.ok(png.data.some((channel, index) => index % 4 !== 3 && channel < 245), name + ' is blank');
    }
    console.log('PASS', name, mode, 'all four PNGs');
  }
} finally {
  await browser?.close();
  await new Promise(resolve => server.close(resolve));
}
