// Compare the scoped hard-break fix against the pinned @bdfkit converter.
// Build browser and native_converter_worker for JS, then run this script.
// Set BDF_CHROME_PATH to a local Chrome executable when Playwright's bundled
// Chromium is unavailable. This test starts only a localhost server.
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { extname, resolve } from 'node:path';
import { chromium } from 'playwright';

const root = resolve(import.meta.dirname, '../..');
const oracle = await readFile(resolve(root, 'node_modules/@bdfkit/convert-all/dist/converter.wasm'));
assert.equal(createHash('sha256').update(oracle).digest('hex'), '6ec4ad1693bd5a51c5036a03826b290d0b42ac907e3d04bda525fbb68569ece5');
const server = createServer(async (req, res) => {
  if (req.url === '/blank.html') return res.writeHead(200, {'content-type': 'text/html'}).end('<!doctype html>');
  try {
    const path = resolve(root, '.' + decodeURIComponent(new URL(req.url, 'http://x').pathname));
    if (!path.startsWith(root + '/')) return res.writeHead(403).end();
    const type = {'.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript', '.wasm': 'application/wasm'}[extname(path)] ?? 'application/octet-stream';
    const data = await readFile(path);
    res.writeHead(200, {'content-type': type}).end(data);
  } catch { res.writeHead(404).end(); }
});
await new Promise((ok, fail) => { server.once('error', fail); server.listen(0, '127.0.0.1', ok); });
let browser;
try {
  const options = {headless: true};
  if (process.env.BDF_CHROME_PATH) options.executablePath = process.env.BDF_CHROME_PATH;
  browser = await chromium.launch(options);
  const page = await browser.newPage();
  await page.goto(`http://127.0.0.1:${server.address().port}/blank.html`);
  const rows = await page.evaluate(async () => {
    const { Converter } = await import('/node_modules/@bdfkit/convert/dist/index.js');
    const { BdfDocument, BufferSource, decodeObject, decodeTextIndex, walk, NoopSink } = await import('/node_modules/@bdfkit/core/dist/index.js');
    const { bdf_create_native_converter } = await import('/_build/js/debug/build/browser/browser.js');
    const upstream = new Converter(new Worker('/node_modules/@bdfkit/convert/dist/worker.js', {type:'module'}), '/node_modules/@bdfkit/convert-all/dist/converter.wasm');
    const moon = bdf_create_native_converter('/_build/js/debug/build/native_converter_worker/native_converter_worker.js');
    await Promise.all([upstream.ready, moon.ready]);
    const inspect = async (converter, source) => {
      const result = await converter.convert(new TextEncoder().encode(source), {name:'case.md'});
      const doc = await BdfDocument.open(new BufferSource(result.bdf));
      const view = doc.manifest.views[0];
      const text = view.textIndex ? decodeTextIndex(await doc.part(view.textIndex)).map(r => r.text).join('') : '';
      const positions = [];
      class Sink extends NoopSink { fillText(t, x, y) { positions.push({t,y}); } }
      for (const pg of view.pages) for (const layer of pg.layers) walk(decodeObject(await doc.part(layer.obj)), new Sink());
      const lines = [];
      for (const item of positions) {
        const prev = lines.at(-1);
        if (prev && prev.y === item.y) prev.text += item.t;
        else lines.push({y:item.y, text:item.t});
      }
      return {text, lines:lines.map(l => l.text)};
    };
    const cases = [
      ['cjk-soft','日本\n語','日本語',['日本語']],
      ['bare-slash-tag','Use <tag/  \r\nB > C','Use <tag/B > C',['Use <tag/','B > C']],
      ['malformed-tag','Use <tag\\  \r\nB > C','Use <tag\\B > C',['Use <tag\\','B > C']],
      ['cjk-emphasis','日本**語**\n文章','日本語文章',['日本語文章']],
      ['two-space','日本  \n語','日本語',['日本','語']],
      ['two-space-crlf','日本  \r\n語','日本語',['日本','語']],
      ['backslash','日本\\\n語','日本語',['日本','語']],
      ['backslash-crlf','日本\\\r\n語','日本語',['日本','語']],
      ['code-span','`A  \nB`','A B',['A B']],
      ['escaped-backslash','A\\\\\nB','A\\ B',['A\\ B']],
    ];
    const rows = [];
    for (const [name, source, text, lines] of cases) rows.push({name, text, lines, upstream:await inspect(upstream,source), moon:await inspect(moon,source)});
    upstream.terminate(); moon.terminate();
    return rows;
  });
  for (const row of rows) for (const side of ['upstream','moon']) {
    assert.equal(row[side].text, row.text, `${row.name}: ${side} text`);
    assert.deepEqual(row[side].lines, row.lines, `${row.name}: ${side} lines`);
  }
  console.log(`Fixed upstream and MoonBit: ${rows.length}/${rows.length} scoped cases passed`);
} finally {
  if (browser) await browser.close();
  await new Promise(ok => server.close(ok));
}
