import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import { resolve } from 'node:path';
import { chromium } from 'playwright';

const [bdf, bundle, extendedBdf] = process.argv.slice(2);
if (!bdf || !bundle || (process.argv.length !== 4 && process.argv.length !== 5)) {
  throw Error('usage: viewer-test.mjs FIXTURE.bdf EXACT_PAGES_DIRECTORY [EXTENDED.bdf]');
}
// Interior pixels for the synthetic outlines placed at (20, 76) at scale 1.
const extendedProbes = [
  { name: 'fraction', ink: {
    numeratorLeft: [30, 56], numeratorOp: [48, 56], numeratorRight: [65, 56],
    rule: [48, 67], denominatorLeft: [30, 79], denominatorOp: [48, 79], denominatorRight: [65, 79],
  } },
  { name: 'radical', ink: {
    degree: [24, 55], hook: [32, 75], rule: [85, 51], radicand: [52, 66], plus: [77, 66], one: [101, 66],
  } },
  { name: 'sum', ink: {
    operator: [42, 67], upperLimit: [43, 37], lowerLeft: [26, 98], lowerEquals: [43, 98],
    lowerRight: [60, 98], body: [80, 66],
  } },
  { name: 'integral', ink: { operator: [32, 68], upperScript: [56, 49], lowerScript: [56, 82], body: [77, 66] } },
  { name: 'delimited fraction', ink: {
    leftTop: [30, 49], leftBottom: [30, 86], numerator: [55, 56], rule: [55, 67], denominator: [55, 79],
    rightTop: [77, 49], rightBottom: [77, 86],
  } },
  { name: 'relation', ink: { minus: [29, 66], alpha: [50, 66], relation: [74, 66], beta: [99, 66] } },
];
const files = new Map([
  ['/fixture.bdf', [bdf, 'application/octet-stream']],
  ['/browser.js', [resolve(bundle, 'browser.js'), 'text/javascript']],
  ['/render_worker.js', [resolve(bundle, 'render_worker.js'), 'text/javascript']],
]);
if (extendedBdf) {
  files.set('/extended.bdf', [extendedBdf, 'application/octet-stream']);
}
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
  const result = await page.evaluate(async ({ hasExtended, probes }) => {
    const { bdf_create_viewer } = await import('/browser.js');
    const waitCanvas = async (viewer, index, width, height) => {
      viewer.scrollToPage(index);
      const deadline = performance.now() + 8000;
      while (true) {
        const c = viewer.stage.querySelector(`div[data-bdf-page="${index}"] canvas`);
        if (c?.dataset.loaded === 'ready' && c.width === width && c.height === height) {
          return c;
        }
        if (performance.now() > deadline) {
          throw Error(`Viewer canvas ${index} not ready at scale 1: ${c?.width}x${c?.height} ${c?.dataset.loaded}`);
        }
        await new Promise((done) => requestAnimationFrame(done));
      }
    };
    const pixelStatus = (cx, x, y, darkThreshold = 32) => {
      const [red, green, blue, alpha] = cx.getImageData(x, y, 1, 1).data;
      if (alpha < 250) return 'not-painted';
      if (Math.max(red, green, blue) < darkThreshold) return 'black';
      if (Math.min(red, green, blue) > 240) return 'white';
      return 'edge';
    };
    const buffer = await (await fetch('/fixture.bdf')).arrayBuffer();
    const host = document.createElement('section');
    host.style.cssText = 'position:fixed;inset:0;background:white';
    document.body.append(host);
    const viewer = bdf_create_viewer(host, { workerUrl: '/render_worker.js', layout: 'single' });
    const out = [];
    try {
      await viewer.open({ kind: 'buffer', buffer });
      if (viewer.view.id !== 'pages') throw Error(`Unexpected view: ${viewer.view.id}`);
      viewer.setZoom(1);
      const sample = (c, bx, by) => {
        const cx = c.getContext('2d');
        return {
          w: c.width,
          h: c.height,
          baseline: pixelStatus(cx, bx + 8, by - 8),
          sup: pixelStatus(cx, bx + 25, by - 24),
          sub: pixelStatus(cx, bx + 84, by + 6),
          blankAboveBase: pixelStatus(cx, bx + 8, by - 24),
          blankBelowSup: pixelStatus(cx, bx + 25, by - 8),
          blankBelowSub: pixelStatus(cx, bx + 84, by + 18),
        };
      };
      for (const [i, x, y] of [[0, 20, 44], [1, 50, 100]]) {
        out.push(sample(await waitCanvas(viewer, i, 180, 132), x, y));
      }
    } finally {
      viewer.destroy();
      host.remove();
    }
    let extOut = null;
    if (hasExtended) {
      const extBuf = await (await fetch('/extended.bdf')).arrayBuffer();
      const extHost = document.createElement('section');
      extHost.style.cssText = 'position:fixed;inset:0;background:white';
      document.body.append(extHost);
      const extViewer = bdf_create_viewer(extHost, { workerUrl: '/render_worker.js', layout: 'single' });
      extOut = [];
      try {
        await extViewer.open({ kind: 'buffer', buffer: extBuf });
        if (extViewer.view.id !== 'pages') throw Error(`Unexpected extended view: ${extViewer.view.id}`);
        extViewer.setZoom(1);
        for (const [i, { ink }] of probes.entries()) {
          const c = await waitCanvas(extViewer, i, 220, 140);
          const cx = c.getContext('2d');
          const img = cx.getImageData(0, 0, c.width, c.height).data;
          let blackInk = 0;
          for (let y = 15; y < 125; y++) {
            for (let x = 10; x < 210; x++) {
              const p = (y * c.width + x) * 4;
              if (img[p + 3] >= 250 && Math.max(img[p], img[p + 1], img[p + 2]) < 32) {
                blackInk++;
              }
            }
          }
          extOut.push({
            page: i,
            w: c.width,
            h: c.height,
            blackInk,
            // The thin fraction rule can cover only part of a pixel.
            components: Object.fromEntries(Object.entries(ink).map(([name, [x, y]]) =>
              [name, pixelStatus(cx, x, y, 96)])),
            topLeft: pixelStatus(cx, 4, 4),
            topRight: pixelStatus(cx, 215, 4),
            bottomLeft: pixelStatus(cx, 4, 135),
            bottomRight: pixelStatus(cx, 215, 135),
          });
        }
      } finally {
        extViewer.destroy();
        extHost.remove();
      }
    }
    return { pages: out, extended: extOut };
  }, { hasExtended: Boolean(extendedBdf), probes: extendedProbes });
  const expected = { w: 180, h: 132, baseline: 'black', sup: 'black', sub: 'black',
    blankAboveBase: 'white', blankBelowSup: 'white', blankBelowSub: 'white' };
  assert.deepEqual(result.pages, [expected, expected]);
  if (extendedBdf) {
    assert.equal(result.extended.length, extendedProbes.length);
    for (const p of result.extended) {
      assert.equal(p.w, 220);
      assert.equal(p.h, 140);
      assert.ok(p.blackInk > 0, `page ${p.page} rendered zero black ink`);
      for (const [component, status] of Object.entries(p.components)) {
        assert.equal(status, 'black', `page ${p.page} ${extendedProbes[p.page].name}: missing ${component} ink`);
      }
      assert.equal(p.topLeft, 'white');
      assert.equal(p.topRight, 'white');
      assert.equal(p.bottomLeft, 'white');
      assert.equal(p.bottomRight, 'white');
    }
  }
  assert.deepEqual(errors, []);
  console.log(JSON.stringify(extendedBdf ? { pages: result.pages, extended: result.extended, errors } : { pages: result.pages, errors }));
} finally {
  await browser?.close();
  await new Promise((done) => server.close(done));
}
