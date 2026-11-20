// Run after building the browser package. No network fixtures are needed.
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { chromium } from 'playwright';

const url = 'http://viewer-page-links.test';
const module = await readFile(process.env.BDF_VIEWER_MODULE ??
  new URL('../../_build/js/debug/build/browser/browser.js', import.meta.url));
const browser = await chromium.launch({
  headless: true,
  executablePath: process.env.BDF_CHROMIUM,
});

try {
  const page = await browser.newPage();
  await page.route(url + '/**', route => {
    if (route.request().url() === url + '/browser.js') {
      return route.fulfill({ contentType: 'text/javascript', body: module });
    }
    return route.fulfill({ body: '<!doctype html><title>Viewer page link test</title>', contentType: 'text/html' });
  });
  await page.goto(url);
  await page.evaluate(async () => {
    const moon = await import('/browser.js');
    const pages = Array.from({ length: 12 }, () => ({ w: 260, h: 200, layers: [] }));
    const manifest = { bdf: 1, opset: 1, unit: 'pt', parts: [], views: [
      { id: 'main', kind: 'fixed', pages },
      { id: 'second', kind: 'flow', pages: pages.slice(0, 3) },
    ] };
    function renderer() {
      return {
        open: async () => structuredClone(manifest),
        close: async () => {},
        page: async () => createImageBitmap(new ImageData(1, 1)),
        content: async (view, index) => ({
          nodes: [], runs: [],
          links: index === 0 ? [
            '#page=1', '#page=2', '#page=7', '#page=10', '#page=11', '#page=12',
            '#page=99', '#view=second&page=2', 'https://example.org/', 'mailto:test@example.org',
            '#page=0', 'javascript:alert(1)',
          ].map((url, i) => ({ url, x: 15 + 26 * (i % 8), y: 12 + 30 * Math.floor(i / 8), w: 20, h: 20, after: -1, node: -1 })) : [],
        }),
      };
    }
    const create = (id, parent = document.body) => {
      const host = document.createElement('div');
      host.id = id;
      host.style.cssText = 'width:320px;height:145px';
      parent.append(host);
      const options = { renderer: renderer(), find: false };
      return id === 'one' ? new moon.Viewer(host, options) : moon.bdf_create_viewer(host, options);
    };
    const source = () => ({ kind: 'buffer', buffer: new ArrayBuffer(0) });
    const one = create('one');
    const two = create('two');
    await one.open(source());
    await two.open(source());
    window.linksTest = { one, two, source, create };
    const scroll = Element.prototype.scrollIntoView;
    window.scrolled = [];
    Element.prototype.scrollIntoView = function(options) {
      scrolled.push({ node: this, tag: this.tagName, index: this.dataset.bdfPage });
      scroll.call(this, options);
    };
  });
  const pageLink = (host, number) => page.locator(`#${host} div[data-bdf-page="0"] a[href="#page=${number}"]`);
  await pageLink('one', 7).waitFor();
  await pageLink('two', 7).waitFor();

  async function lastScroll(index, count = 1, viewer = 'one') {
    assert.deepEqual(await page.evaluate(({ index, viewer }) => {
      const stage = linksTest[viewer].stage;
      const frame = [...stage.querySelectorAll(`:scope > div > div[data-bdf-page="${index}"]`)]
        .find(candidate => candidate.parentElement !== linksTest.stale);
      const list = scrolled.splice(0);
      return list.map(entry => [
        entry.tag, entry.index, entry.node === frame,
        frame !== null && Math.abs(frame.getBoundingClientRect().top - stage.getBoundingClientRect().top) < 2,
      ]);
    }, { index, viewer }), Array.from({ length: count }, () => ['DIV', String(index), true, true]));
  }
  await page.evaluate(() => linksTest.one.scrollToPage(10));
  await lastScroll(10);
  await page.evaluate(() => { linksTest.one.scrollToPage(0); scrolled.length = 0; });
  await pageLink('one', 7).click();
  await lastScroll(6);
  assert.equal(new URL(page.url()).hash, '', 'activation must not change the host fragment');
  await page.evaluate(() => { linksTest.one.scrollToPage(0); scrolled.length = 0; });
  await pageLink('one', 11).focus();
  await page.keyboard.press('Enter');
  await lastScroll(10);
  assert.equal(new URL(page.url()).hash, '', 'Enter must not change the host fragment');

  const unchanged = await page.evaluate(() => {
    const { one, two } = linksTest;
    one.scrollToPage(0);
    scrolled.length = 0;
    const source = one.stage.querySelector('a[href="#page=7"]');
    const original = source.getAttribute('href');
    // Record at document level after the stage and suppress the native action.
    const check = (anchor, init = {}, cancelled = false) => {
      let prevented;
      document.addEventListener('click', event => {
        prevented = event.defaultPrevented;
        event.preventDefault();
      }, { once: true });
      if (cancelled) anchor.addEventListener('click', event => event.preventDefault(), { once: true });
      anchor.dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true, ...init }));
      return prevented;
    };
    const ignored = [{ ctrlKey: true }, { metaKey: true }, { shiftKey: true }, { altKey: true }, { button: 1 }, { button: 2 }]
      .map(init => check(source, init));
    const cancelled = check(source, {}, true);
    const outOfRange = check(one.stage.querySelector('a[href="#page=99"]'));
    const crossView = check(one.stage.querySelector('a[data-bdf-view]'));
    source.dataset.bdfPage = '8';
    const mismatched = check(source);
    source.dataset.bdfPage = '7';
    source.setAttribute('href', '#page=0');
    const malformed = check(source);
    source.setAttribute('href', '#page=7\n');
    const trailingNewline = check(source);
    source.setAttribute('href', original);
    const web = one.stage.querySelector('a[href^="https:"]');
    const mail = one.stage.querySelector('a[href^="mailto:"]');
    const external = [check(web), check(mail), web.target, web.rel, mail.target];
    const blocked = one.stage.querySelector('a[href="#page=0"],a[href^="javascript:"]') === null;
    for (const bad of [-1, 1.5, NaN, Infinity, 12, '6']) one.scrollToPage(bad);
    return {
      ignored, cancelled, outOfRange, crossView, mismatched, malformed, trailingNewline, external, blocked,
      navigation: scrolled.length, first: one.stage.scrollTop, second: two.stage.scrollTop,
    };
  });
  assert.deepEqual(unchanged, {
    ignored: Array(6).fill(false), cancelled: true,
    outOfRange: false, crossView: false, mismatched: false, malformed: false, trailingNewline: false,
    external: [false, false, '_blank', 'noopener noreferrer', '_blank'], blocked: true,
    navigation: 0, first: 0, second: 0,
  });

  await page.evaluate(() => {
    const { one, create } = linksTest;
    linksTest.stale = one.stage.querySelector(':scope > div');
    // The nested viewer's frame has the same indices, but belongs to it.
    linksTest.nested = create('nested', linksTest.stale);
    return linksTest.nested.open(linksTest.source());
  });
  await pageLink('nested', 2).waitFor();
  await pageLink('nested', 2).click();
  await lastScroll(1, 1, 'nested');
  await page.evaluate(async () => {
    const { one, nested, stale } = linksTest;
    nested.destroy();
    one.setView('second');
    one.stage.prepend(stale);
    one.scrollToPage(2);
  });
  await lastScroll(2);
  await page.evaluate(() => {
    const { one, stale } = linksTest;
    const link = stale.querySelector('a[href="#page=2"]');
    document.addEventListener('click', event => event.preventDefault(), { once: true });
    link.click();
    stale.remove();
  });
  await lastScroll(1, 0);
  await page.evaluate(() => {
    linksTest.one.scrollToPage(0);
    scrolled.length = 0;
  });
  await pageLink('one', 2).click();
  await lastScroll(1);
  assert.equal(new URL(page.url()).hash, '', 'flow activation must not change the host fragment');

  await page.evaluate(async () => {
    const { one, source } = linksTest;
    await one.open(source());
    await one.open(source());
    one.setLayout('continuous');
    one.setZoom(1.3);
  });
  await pageLink('one', 2).waitFor();
  await pageLink('one', 2).click();
  await lastScroll(1);
  await pageLink('two', 7).click();
  await lastScroll(6, 1, 'two');
  const destroyed = await page.evaluate(() => {
    const { one } = linksTest;
    const oldRow = one.stage.firstElementChild;
    one.destroy();
    one.stage.append(oldRow);
    const link = oldRow.querySelector('a[href="#page=2"]');
    const event = new MouseEvent('click', { bubbles: true, cancelable: true });
    link.dispatchEvent(event);
    one.scrollToPage(0);
    return [one.stage.isConnected, event.defaultPrevented, scrolled.length];
  });
  assert.deepEqual(destroyed, [false, false, 0]);
  console.log('PASS viewer page links: API, click, Enter, ownership, invalid inputs, re-open and destroy');
} finally {
  await browser.close();
}
