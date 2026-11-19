import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { test } from 'node:test';
import { chromium } from 'playwright';

const source = await readFile(new URL('./assets/export-ui.js', import.meta.url));
const pageSource = `<!doctype html>
<meta charset="utf-8">
<div data-export-document></div>
<div id="export">
  <section id="panel-md" role="tabpanel">
    <button data-export-run="md">書き出す</button>
    <select data-export-images aria-label="画像">
      <option value="zip">ZIP</option>
      <option value="embed">埋め込み</option>
      <option value="none">含めない</option>
    </select>
    <span data-export-status role="status"></span>
    <textarea data-export-markdown readonly></textarea>
    <a data-export-md-save hidden>保存</a>
  </section>
</div>
<script type="module">
  import { createExportUI } from './export-ui.js';
  const failure = {
    ok: false,
    error: 'Markdown を書き出せませんでした: markdownbdf: object sample missing or invalid',
  };
  const success = { ok: true, markdown: 'Available body', views: 1, files: [] };
  let selected;
  let respond;
  window.selectDocument = (name, marker) => {
    selected = { name, bytes: Uint8Array.of(marker) };
    document.dispatchEvent(new Event('bdf:document'));
  };
  window.selectDocument('valid.bdf', 1);
  window.releaseExport = () => respond(success);
  createExportUI({
    root: document.querySelector('#export'),
    getDocument: () => ({ ...selected }),
    api: { markdown: encoded => {
      const marker = atob(encoded).charCodeAt(0);
      if (marker === 3) {
        return new Promise(resolve => {
          respond = resolve;
          window.exportPending = true;
        });
      }
      if (marker === 4) {
        return { ok: true, markdown: '[CSV](data.csv)', views: 1,
          files: [{ name: 'data.csv', bytes: btoa('Value\\n100\\n') }] };
      }
      return marker === 1 && !window.failCurrent ? success : failure;
    } },
  });
  window.ready = true;
</script>`;

test('Markdown export discards previous output and ignores obsolete requests', async () => {
  const browser = await chromium.launch({
    ...(process.env.BDF_CHROMIUM ? { executablePath: process.env.BDF_CHROMIUM } : {}),
  });
  try {
    const page = await browser.newPage();
    await page.route('https://export-ui.test/**', route => route.request().url().endsWith('export-ui.js')
      ? route.fulfill({ contentType: 'text/javascript', body: source })
      : route.fulfill({ contentType: 'text/html', body: pageSource }));
    await page.goto('https://export-ui.test/');
    await page.waitForFunction(() => window.ready);
    const preview = page.locator('[data-export-markdown]');
    const save = page.locator('[data-export-md-save]');
    const run = page.getByRole('button', { name: '書き出す' });
    const status = page.getByRole('status');

    async function assertCleared(oldUrl) {
      assert.equal(await preview.inputValue(), '');
      assert.equal(await save.getAttribute('href'), null);
      assert.equal(await save.getAttribute('download'), null);
      assert.equal(await save.isHidden(), true);
      if (oldUrl) {
        assert.equal(await page.evaluate(url => fetch(url).then(() => true, () => false), oldUrl), false);
      }
    }

    await run.click();
    await page.waitForFunction(() => document.querySelector('[data-export-markdown]').value);
    assert.equal(await preview.inputValue(), 'Available body');
    assert.equal(await save.getAttribute('download'), 'valid.md');
    const oldUrl = await save.getAttribute('href');
    assert.match(oldUrl ?? '', /^blob:/);
    assert.equal(await page.evaluate(url => fetch(url).then(response => response.text()), oldUrl), 'Available body');

    await page.evaluate(() => window.selectDocument('broken.bdf', 2));
    await assertCleared(oldUrl);
    await run.click();
    await status.filter({ hasText: 'missing or invalid' }).waitFor({ timeout: 3000 });
    assert.equal(await status.evaluate(node => node.classList.contains('error')), true);
    await assertCleared();

    await page.evaluate(() => window.selectDocument('valid.bdf', 1));
    await run.click();
    await page.waitForFunction(() => document.querySelector('[data-export-markdown]').value);
    const retryUrl = await save.getAttribute('href');
    assert.match(retryUrl ?? '', /^blob:/);
    await page.evaluate(() => { window.failCurrent = true; });
    await run.click();
    await status.filter({ hasText: 'missing or invalid' }).waitFor({ timeout: 3000 });
    await assertCleared(retryUrl);

    await page.evaluate(() => window.selectDocument('pending.bdf', 3));
    await run.click();
    await page.waitForFunction(() => window.exportPending);
    await page.evaluate(() => {
      window.selectDocument('broken.bdf', 2);
      window.releaseExport();
    });
    await page.waitForFunction(() => document.querySelector('#panel-md').getAttribute('aria-busy') === 'false');
    await assertCleared();
    assert.equal(await status.textContent(), '');
  } finally {
    await browser.close();
  }
});

test('Markdown packages related CSV regardless of the image option', async () => {
  const browser = await chromium.launch({
    ...(process.env.BDF_CHROMIUM ? { executablePath: process.env.BDF_CHROMIUM } : {}),
  });
  try {
    const page = await browser.newPage();
    await page.route('https://export-ui.test/**', route => route.request().url().endsWith('export-ui.js')
      ? route.fulfill({ contentType: 'text/javascript', body: source })
      : route.fulfill({ contentType: 'text/html', body: pageSource }));
    await page.goto('https://export-ui.test/');
    await page.waitForFunction(() => window.ready);
    const run = page.getByRole('button', { name: '書き出す' });
    const images = page.getByRole('combobox', { name: '画像' });
    const save = page.locator('[data-export-md-save]');
    for (const mode of ['embed', 'none', 'zip']) {
      await page.evaluate(() => window.selectDocument('data.bdf', 4));
      await images.selectOption(mode);
      await run.click();
      await save.waitFor({ state: 'visible' });
      assert.equal(await save.getAttribute('download'), 'data.zip', mode);
      const url = await save.getAttribute('href');
      const result = await page.evaluate(async url => {
        const response = await fetch(url);
        return { type: response.headers.get('content-type'), bytes: [...new Uint8Array(await response.arrayBuffer())] };
      }, url);
      assert.equal(result.type, 'application/zip');
      const bytes = Buffer.from(result.bytes);
      const entries = {};
      for (let offset = 0; bytes.readUInt32LE(offset) === 0x04034b50;) {
        const length = bytes.readUInt32LE(offset + 18);
        const nameSize = bytes.readUInt16LE(offset + 26);
        const dataOffset = offset + 30 + nameSize + bytes.readUInt16LE(offset + 28);
        const name = bytes.toString('utf8', offset + 30, offset + 30 + nameSize);
        entries[name] = bytes.toString('utf8', dataOffset, dataOffset + length);
        offset = dataOffset + length;
      }
      assert.deepEqual(entries, { 'data.md': '[CSV](data.csv)', 'data.csv': 'Value\n100\n' }, mode);
    }
  } finally {
    await browser.close();
  }
});
