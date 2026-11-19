// Actual upstream and MoonBit Worker comparison for CJK source soft breaks.
// BDF_SOFTBREAK_ROOT selects an existing baseline build; RECORD=1 only records.
import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { extname, resolve } from 'node:path';
import { chromium } from 'playwright';

const root = resolve(process.env.BDF_SOFTBREAK_ROOT ?? resolve(import.meta.dirname, '../..'));
const mime = {
  '.html': 'text/html',
  '.js': 'text/javascript',
  '.mjs': 'text/javascript',
  '.wasm': 'application/wasm',
  '.md': 'text/markdown',
};
const server = createServer(async (request, response) => {
  if (request.url === '/blank.html') {
    response.writeHead(200, { 'content-type': 'text/html' });
    response.end('<!doctype html><title>markdown</title>');
    return;
  }
  try {
    const file = resolve(root, '.' + decodeURIComponent(new URL(request.url, 'http://x').pathname));
    if (!file.startsWith(root + '/')) {
      response.writeHead(403).end();
      return;
    }
    const data = await readFile(file);
    response.writeHead(200, { 'content-type': mime[extname(file)] ?? 'application/octet-stream' });
    response.end(data);
  } catch {
    response.writeHead(404).end();
  }
});
await new Promise((resolvePromise, reject) => {
  server.once('error', reject);
  server.listen(0, '127.0.0.1', resolvePromise);
});
const base = 'http://127.0.0.1:' + server.address().port;
const browser = await chromium.launch({ headless: true });
try {
  const page = await browser.newPage();
  await page.goto(base + '/blank.html');
  const result = await page.evaluate(async base => {
    const { Converter } = await import('/node_modules/@bdfkit/convert/dist/index.js');
    const { BdfDocument, BufferSource, decodeObject, decodeTextIndex, opHistogram } = await import('/node_modules/@bdfkit/core/dist/index.js');
    const { bdf_create_native_converter } = await import('/_build/js/debug/build/browser/browser.js');
    const upstream = new Converter(
      new Worker('/node_modules/@bdfkit/convert/dist/worker.js', { type: 'module' }),
      '/node_modules/@bdfkit/convert-all/dist/converter.wasm',
    );
    const moon = bdf_create_native_converter('/_build/js/debug/build/native_converter_worker/native_converter_worker.js');
    await Promise.all([upstream.ready, moon.ready]);
    const inspect = async bdf => {
      const doc = await BdfDocument.open(new BufferSource(bdf));
      const view = doc.manifest.views[0];
      const text = view.textIndex
        ? decodeTextIndex(await doc.part(view.textIndex)).map(run => run.text).join('')
        : '';
      let links = 0;
      for (const view of doc.manifest.views) {
        for (const page of view.pages ?? []) {
          for (const layer of page.layers ?? []) {
            links += opHistogram(decodeObject(await doc.part(layer.obj))).link ?? 0;
          }
        }
      }
      return {
        id: view.id,
        kind: view.kind,
        pages: view.pages.length,
        width: view.pages[0]?.w,
        height: view.pages[0]?.h,
        images: doc.manifest.parts.filter(part => part.t === 'img').length,
        links,
        meta: doc.manifest.meta,
        text,
      };
    };
    const cases = [];
    for (const [name, source] of [
      ['cjk', '日本\n語'], ['emphasis-before', '日本**語**\n文章'],
      ['emphasis-after', '日本\n**語**'], ['inside-emphasis', '**日本\n語**'],
      ['link-before', '[日本](https://example.com)\n語'],
      ['link-after', '日本\n[語](https://example.com)'],
      ['latin', 'English\ntext'], ['mixed', '日本\ntext'],
      ['kana', 'かな\nカナ'], ['hangul', '한\n글'],
      ['literal-space', '日本 語'], ['space-before-break', '日本 \n語'],
      ['hard-break', '日本\\\n語'], ['two-space-break', '日本  \n語'],
      ['inline-code', '`日本 語`'], ['code-break', '`日本\n語`'],
      ['code-trailing-space-cjk', '`日本 \n語`'], ['code-trailing-space-latin', '`abc \ndef`'],
      ['fenced-code', '```\n日本\n語\n```'],
      ['supplementary', '𠀀\n𰀀'], ['emoji', '😀\n語'],
    ]) {
      const data = new TextEncoder().encode(source);
      const read = async converter => { try { return (await inspect((await converter.convert(data, { name: name + '.md' })).bdf)).text; } catch { return { error: true }; } };
      cases.push({ name, source, upstream: await read(upstream), moon: await read(moon) });
    }
    upstream.terminate(); moon.terminate(); return cases;
  }, base);
  if (process.env.BDF_SOFTBREAK_RECORD !== '1') {
    // These parser gaps predate this patch and must not be called parity passes.
    const existing = new Map([
      ['space-before-break', '日本 語'],
      ['code-break', '日本語'], ['supplementary', { error: true }], ['emoji', '語'],
    ]);
    if (process.env.BDF_SOFTBREAK_ROOT) existing.set('two-space-break', '日本 語');
    for (const row of result) {
      if (existing.has(row.name)) assert.deepEqual(row.moon, existing.get(row.name), row.name + ' baseline preservation');
      else { assert.equal(typeof row.moon, 'string', row.name); assert.equal(row.moon, row.upstream, row.name); }
    }
  }
  console.log(JSON.stringify(result, null, 2));
} finally { await browser.close(); await new Promise(resolve => server.close(resolve)); }
