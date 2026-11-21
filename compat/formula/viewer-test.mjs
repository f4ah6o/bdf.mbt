import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import { resolve } from 'node:path';
import { chromium } from 'playwright';

const [bdf, bundle] = process.argv.slice(2);
if (!bdf || !bundle || process.argv.length !== 4) {
  throw Error('usage: viewer-test.mjs FIXTURE.bdf EXACT_PAGES_DIRECTORY');
}
const files = new Map([
  ['/fixture.bdf', [bdf, 'application/octet-stream']],
  ['/browser.js', [resolve(bundle, 'browser.js'), 'text/javascript']],
  ['/render_worker.js', [resolve(bundle, 'render_worker.js'), 'text/javascript']],
]);
const server = createServer(async (req, res) => {
  if (req.url === '/') {
    res.writeHead(200, { 'content-type': 'text/html' }).end('<!doctype html><title>Formula object smoke</title>');
    return;
  }
  try {
    const [p, mime] = files.get(req.url) ?? [];
    if (!p) return res.writeHead(404).end();
    res.writeHead(200, { 'content-type': mime }).end(await readFile(p));
  } catch {
    res.writeHead(404).end();
  }
});
await new Promise((ok, fail) => {
  server.once('error', fail);
  server.listen(0, '127.0.0.1', ok);
});
let browser;
try {
  browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 900, height: 750 }, deviceScaleFactor: 1 });
  const errors = [];
  page.on('pageerror', (e) => errors.push(e.message));
  await page.goto(`http://127.0.0.1:${server.address().port}/`);
  const reports = await page.evaluate(async () => {
    const { bdf_create_viewer } = await import('/browser.js');
    const buffer = await (await fetch('/fixture.bdf')).arrayBuffer();
    const host = document.createElement('section');
    host.style.cssText = 'position:fixed;inset:0;background:white';
    document.body.append(host);
    const viewer = bdf_create_viewer(host, { workerUrl: '/render_worker.js', layout: 'single' });
    try {
      await viewer.open({ kind: 'buffer', buffer });
      if (viewer.view.id !== 'pages') throw Error(`Unexpected view: ${viewer.view.id}`);
      viewer.setZoom(1);
      const sample = (c, bx, by) => {
        const cx = c.getContext('2d');
        const status = (x, y) => {
          const [red, green, blue, alpha] = cx.getImageData(x, y, 1, 1).data;
          if (alpha < 250) return 'not-painted';
          if (Math.max(red, green, blue) < 32) return 'black';
          if (Math.min(red, green, blue) > 240) return 'white';
          return 'edge';
        };
        return {
          w: c.width,
          h: c.height,
          baseline: status(bx + 8, by - 8),
          sup: status(bx + 25, by - 24),
          sub: status(bx + 84, by + 6),
          blankAboveBase: status(bx + 8, by - 24),
          blankBelowSup: status(bx + 25, by - 8),
          blankBelowSub: status(bx + 84, by + 18),
        };
      };
      const out = [];
      for (const [i, x, y] of [[0, 20, 44], [1, 50, 100]]) {
        viewer.scrollToPage(i);
        const deadline = performance.now() + 8000;
        while (true) {
          const c = viewer.stage.querySelector(`div[data-bdf-page="${i}"] canvas`);
          if (c?.dataset.loaded === 'ready' && c.width === 180 && c.height === 132) {
            out.push(sample(c, x, y));
            break;
          }
          if (performance.now() > deadline) throw Error(`Viewer canvas ${i} not ready at scale 1: ${c?.width}x${c?.height} ${c?.dataset.loaded}`);
          await new Promise((done) => requestAnimationFrame(done));
        }
      }
      return out;
    } finally {
      viewer.destroy();
      host.remove();
    }
  });
  const expected = { w: 180, h: 132, baseline: 'black', sup: 'black', sub: 'black',
    blankAboveBase: 'white', blankBelowSup: 'white', blankBelowSub: 'white' };
  assert.deepEqual(reports, [expected, expected]);
  assert.deepEqual(errors, []);
  console.log(JSON.stringify({ pages: reports, errors }));
} finally {
  await browser?.close();
  await new Promise((done) => server.close(done));
}
