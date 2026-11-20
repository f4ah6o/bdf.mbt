// Run after building the browser package. All fixtures and requests are local.
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { chromium } from 'playwright';

const origin = 'http://viewer-link-hitbox.test';
const bundle = await readFile(process.env.BDF_VIEWER_MODULE ??
  new URL('../../_build/js/debug/build/browser/browser.js', import.meta.url));
const browser = await chromium.launch({ headless: true, executablePath: process.env.BDF_CHROMIUM });

try {
  const page = await browser.newPage({ viewport: { width: 1000, height: 900 } });
  await page.route(origin + '/**', route => new URL(route.request().url()).pathname === '/browser.js'
    ? route.fulfill({ contentType: 'text/javascript', body: bundle })
    : route.fulfill({
      contentType: 'text/html',
      body: '<!doctype html><div id="host" style="width:900px;height:640px"></div>',
    }));
  await page.goto(origin);
  await page.evaluate(async () => {
    const module = await import('/browser.js');
    const pages = width => Array.from({ length: 3 }, () => ({ w: width, h: 250, layers: [] }));
    const manifest = {
      bdf: 1, opset: 1, unit: 'pt', parts: [], views: [
        { id: 'main', kind: 'fixed', pages: pages(200) },
        { id: 'other', kind: 'scroll', pages: pages(90) },
      ],
    };
    const link = (url, x, y, w, h, node = -1) => ({ url, x, y, w, h, after: -1, node });
    const data = {
      nodes: [{ kind: 'figure', alt: 'Figure', bounds: { x: 10, y: 100, w: 120, h: 50 } }],
      runs: [
        { text: 'Linked', x: 16, y: 135, size: 12, advance: 36, ordinal: 0, node: 0 },
        { text: 'Selectable', x: 100, y: 160, size: 12, advance: 52, ordinal: 1, sep: 1 },
      ],
      links: [
        link('#page=2', -1073741824, 20, 1073741952, 20),
        link('#page=3', -45, 50, 20, 20),
        link('https://example.invalid/edge', 200, 50, 10, 20),
        link('https://example.invalid/zero', 20, 50, 0, 20),
        link('https://example.invalid/negative', 40, 50, -4, 20),
        link('https://example.invalid/regular', 145, 65, 35, 20),
        link('https://example.invalid/text', -10, 110, 80, 45, 0),
        link('https://example.invalid/nonfinite', 0, 0, NaN, NaN),
        link('https://example.invalid/overflow', 1e308, 5, 1e308, 20),
        link('#view=other&page=1', 20, 210, 30, 15),
      ],
    };
    const renderer = {
      open: async () => structuredClone(manifest),
      close: async () => {},
      page: async () => createImageBitmap(new ImageData(1, 1)),
      content: async (_view, index) => index === 0 ? data : { nodes: [], runs: [], links: [] },
    };
    window.viewer = module.bdf_create_viewer(document.getElementById('host'), { renderer, find: false });
    await viewer.open({ kind: 'buffer', buffer: new ArrayBuffer(0) });
    window.moves = [];
    const scroll = Element.prototype.scrollIntoView;
    Element.prototype.scrollIntoView = function (options) {
      moves.push([this.tagName, this.dataset.bdfPage]);
      scroll.call(this, options);
    };
  });

  const frame = page.locator('div[data-bdf-page="0"]');
  const visible = frame.locator('a[href="#page=2"]');
  const external = frame.locator('a[href="https://example.invalid/regular"]');
  await visible.waitFor();
  const anchors = await frame.locator('a').evaluateAll(links => links.map(link => link.getAttribute('href')));
  assert.deepEqual(anchors, [
    'https://example.invalid/text', '#page=2', 'https://example.invalid/regular', '#view=other&page=1',
  ]);
  assert.deepEqual(await external.evaluate(a => [a.target, a.rel]), ['_blank', 'noopener noreferrer']);
  const crossView = frame.locator('a[data-bdf-view]');
  assert.deepEqual(await crossView.evaluate(a => [a.dataset.bdfView, a.dataset.bdfPage]), ['other', '1']);
  for (const link of [external, crossView]) {
    // Catch native navigation after the viewer's event handler has run.
    assert.equal(await link.evaluate(anchor => {
      let handled;
      document.addEventListener('click', event => {
        handled = event.defaultPrevented;
        event.preventDefault();
      }, { once: true });
      anchor.dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true }));
      return handled;
    }), false);
  }
  assert.deepEqual(await page.evaluate(() => moves), []);
  const content = await frame.evaluate(root => {
    const canvas = root.querySelector('canvas').getBoundingClientRect();
    const [linked, plain] = root.querySelectorAll('[data-bdf-ordinal]');
    const selection = getSelection();
    selection.setBaseAndExtent(linked.firstChild, 0, plain.firstChild, plain.textContent.length);
    const copy = new ClipboardEvent('copy', { bubbles: true, cancelable: true, clipboardData: new DataTransfer() });
    linked.dispatchEvent(copy);
    const result = {
      linkedX: linked.getBoundingClientRect().left - canvas.left,
      linkedTarget: linked.closest('a')?.getAttribute('href'),
      plainTarget: plain.closest('a'),
      ordinals: [linked.dataset.bdfOrdinal, plain.dataset.bdfOrdinal],
      copy: copy.clipboardData.getData('text/plain'),
    };
    selection.removeAllRanges();
    return result;
  });
  assert.deepEqual(content, {
    linkedX: 16, linkedTarget: 'https://example.invalid/text', plainTarget: null,
    ordinals: ['0', '1'], copy: 'Linked Selectable',
  });

  async function geometry() {
    return visible.evaluate(link => {
      const frame = link.closest('div[data-bdf-page]');
      const canvas = frame.querySelector('canvas').getBoundingClientRect();
      const rect = link.getBoundingClientRect();
      return [rect.left - canvas.left, rect.top - canvas.top, rect.width, rect.height];
    });
  }
  assert.deepEqual(await geometry(), [0, 20, 128, 20]);
  await visible.focus();
  await page.keyboard.press('Tab');
  assert.equal(await page.evaluate(() => document.activeElement.getAttribute('href')), await external.getAttribute('href'));
  await visible.focus();
  await page.keyboard.press('Enter');
  assert.deepEqual(await page.evaluate(() => moves.splice(0)), [['DIV', '1']]);

  await page.evaluate(() => { viewer.scrollToPage(0); viewer.setZoom(2); moves.length = 0; });
  await visible.waitFor();
  assert.deepEqual(await geometry(), [0, 40, 256, 40]);
  await visible.click();
  assert.deepEqual(await page.evaluate(() => moves.splice(0)), [['DIV', '1']]);
  assert.equal(new URL(page.url()).hash, '');

  await page.evaluate(() => { viewer.setView('other'); viewer.scrollToPage(0); moves.length = 0; });
  await visible.waitFor();
  assert.deepEqual(await geometry(), [0, 40, 180, 40]);
  await visible.click();
  assert.deepEqual(await page.evaluate(() => [viewer.view.id, moves.splice(0)]), ['other', [['DIV', '1']]]);
  console.log('PASS paged link hitboxes: clipped CSS, invalid rectangles, text copy, focus, zoom and view ownership');
} finally {
  await browser.close();
}
