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
  const baselineWorker = process.env.BDF_MARKDOWN_BASELINE_WORKER;
  const rows = await page.evaluate(async (baselineWorker) => {
    const { Converter } = await import('/node_modules/@bdfkit/convert/dist/index.js');
    const { BdfDocument, BufferSource, decodeObject, decodeTextIndex, walk, NoopSink } = await import('/node_modules/@bdfkit/core/dist/index.js');
    const { bdf_create_native_converter } = await import('/_build/js/debug/build/browser/browser.js');
    const upstream = new Converter(new Worker('/node_modules/@bdfkit/convert/dist/worker.js', {type:'module'}), '/node_modules/@bdfkit/convert-all/dist/converter.wasm');
    const moon = bdf_create_native_converter('/_build/js/debug/build/native_converter_worker/native_converter_worker.js');
    const baseline = baselineWorker ? bdf_create_native_converter(baselineWorker) : null;
    await Promise.all([upstream.ready, moon.ready, ...(baseline ? [baseline.ready] : [])]);
    const inspect = async (converter, source) => {
      const result = await converter.convert(new TextEncoder().encode(source), {name:'case.md'});
      const doc = await BdfDocument.open(new BufferSource(result.bdf));
      const view = doc.manifest.views[0];
      const text = view.textIndex ? decodeTextIndex(await doc.part(view.textIndex)).map(r => r.text).join('') : '';
      const positions = [];
      let imageCount = 0;
      class Sink extends NoopSink { fillText(t, x, y) { positions.push({t,y}); } image() { imageCount++; } }
      for (const pg of view.pages) for (const layer of pg.layers) walk(decodeObject(await doc.part(layer.obj)), new Sink());
      const lines = [];
      for (const item of positions) {
        const prev = lines.at(-1);
        if (prev && prev.y === item.y) prev.text += item.t;
        else lines.push({y:item.y, text:item.t});
      }
      return {text, lines:lines.map(l => l.text), warnings: result.warnings ?? [], imageCount};
    };
    const cases = [
      ['literal-delimiters','*A  \n*B','*A*B',['*A','*B']],
      ['cjk-soft','日本\n語','日本語',['日本語']],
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
    if (baseline) {
      const legacyCases = [
        ['footnote-marker-underscore', 'A  \nB [L](url) [^_]\n\n[^_]: note'],
        ['footnote-marker-crossline', 'A [L](url)  \nB [^_]\n\n[^_]: note'],
        ['footnote-marker-star', 'A  \nB [L](url) [^*]\n\n[^*]: note'],
        ['footnote-marker-strike', 'A  \nB [L](url) [^~]\n\n[^~]: note'],
        ['crlf-padded-odd-backslash', 'A\\  \r\nB'],
        ['crlf-padded-three-backslashes', 'A\\\\\\  \r\nB'],

        ['flattened-task-lf', '- - A\n\n    [x]  \n    B'],
        ['flattened-task-crlf', '- - A\r\n\r\n    [x]  \r\n    B'],
        ['flattened-task-gif-lf', '- - A\n\n    [x]  \n    B ![L](data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7)'],
        ['flattened-task-gif-crlf', '- - A\r\n\r\n    [x]  \r\n    B ![L](data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7)'],

        ['nested-first-list-paragraph', '- - A\n\n    B\n\n  [x] C'],
        ['alternate-link-owner', '*[* *[L](u  \r\n*z)*'],
        ['alternate-image-owner', '*[* *![x](x.png "t  \r\n*z")*'],
        ['truncated-strike-lf', '~~[x](u  \nY~~)'],
        ['truncated-strike-crlf', '~~[x](u  \r\nY~~)'],
        ['fallback-orphan-lf', '*[x*](u  \nZ)'],
        ['fallback-orphan-crlf', '*[x*](u  \r\nZ)'],
        ['fallback-metadata-plus-text', '*A [L](https://example.com "title  \r\n*more") Z*\r\nC  \r\nD'],
        ['fallback-image-effects', '- [x] *A ![alt\n  *](x.png)\n  C  \n  D'],

        ['html-first-list-paragraph', '- <div>A</div>\n\n  [x] B'],
        ['html-first-task-paragraph', '- <div>[x] A</div>\n\n  [x] B'],
        ['softbreak-only-delimiter', '*A\n*B'],
        ['metadata-task-image-lf', '- [x] A ![L](data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7  \n  "title") B'],
        ['metadata-task-image-crlf', '- [x] A ![L](data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7 "ti  \r\n  tle") B'],
        ['metadata-emphasis-crlf', '*A [L](https://example.com "title  \r\n*more") Z*'],
        ['link-title-boundary-lf', '*A\n*B [L](https://example.com  \n"title")'],
        ['link-title-boundary-crlf', '*A\r\n*B [L](https://example.com  \r\n"title")'],
        ['image-title-boundary-lf', '*A\n*B ![L](x.png  \n"title")'],
        ['image-title-boundary-crlf', '*A\r\n*B ![L](x.png  \r\n"title")'],
        ['task-svg-legacy', '- [x] A <svg width="10" height="10"><rect width="10" height="10"/></svg> B'],
        ['protected-bare-cr', 'A  \rB < C'],
        ['formatted-literal-task', '- **[x]** B'],
        ['hidden-svg-sprite', 'A  \nB <svg style="display:none"><defs></defs></svg>'],
        ['task-after-heading', '- [x]  \n  ===\n\n  [x]\\\n  B'],
        ['footnote-angle', 'A  \nB[^a<b]\n\n[^a<b]: note'],
        ['nested-footnote-angle', '> - A  \n>   B[^a<b]\n\n[^a<b]: note'],
        ['tab-task', '- [x]\t  \n  B'],
        ['ordered-tab-task', '1. [X]\t  \n   B'],
        ['math-angle', 'A  \nB $x<y$'],
        ['math-backtick', 'A  \nB $`x`$'],
        ['inline-svg', 'A  \nB <svg width="10" height="10"><rect width="10" height="10"/></svg> C'],
        ['html-lf', 'A <wbr  \nclass="x">B'],
        ['html-crlf', 'A <wbr  \r\nclass="x">B'],
        ['html-complete', 'A <wbr>  \nB'],
        ['escaped-angle', 'Use \\<tag  \nnext'],
        ['unclosed-angle', 'Use <tag  \nnext'],
        ['bare-slash-tag', 'Use <tag/  \r\nB > C'],
        ['malformed-tag', 'Use <tag\\  \r\nB > C'],
        ['nested-unquoted-angle', 'Use <tag  \r\nB < C > D'],
      ];
      for (const [name, source] of legacyCases) rows.push({name, baselineOnly:true,
        baseline:await inspect(baseline,source), moon:await inspect(moon,source),
        upstream:await inspect(upstream,source)});
      rows.push({name:'emphasis-existing-difference', baselineTransition:true,
        baseline:await inspect(baseline,'*A  \n*B*'), moon:await inspect(moon,'*A  \n*B*'),
        upstream:await inspect(upstream,'*A  \n*B*')});
      baseline.terminate();
    }
    for (const [name, source, expected] of [
      ['metadata-emphasis-plus-real-break', '*A [L](https://example.com "title  \r\n*more") Z*\r\nC  \r\nD', {text:'A [L](https://example.com "title more") Z* C D', lines:['A [L](https://example.com "title more") Z* C D'], warnings:[], imageCount:0}],
      ['mixed-soft-hard-emphasis', '*A\n*B\nC  \nD', {text:'A B CD', lines:['A B C','D'], warnings:[], imageCount:0}],
      ['ordinary-image-syntax-effects', '- [x] *A ![alt\n  *](x.png)\n  C  \n  D', {text:'A ![alt ](x.png) C D', lines:['A ![alt ](x.png) C D'], warnings:[], imageCount:0}],
      ['orphan-destination-lf', '*[x*](u  \nZ)', {text:'[x](u Z)', lines:['[x](u Z)'], warnings:[], imageCount:0}],
      ['orphan-destination-crlf', '*[x*](u  \r\nZ)', {text:'[x](u Z)', lines:['[x](u Z)'], warnings:[], imageCount:0}],
      ['multiline-link-label', '[A  \nB](https://example.com)', {text:'AB', lines:['A','B'], warnings:[], imageCount:0}],
    ]) rows.push({name, regression:true, moon:await inspect(moon,source), expected});
    // Bounded performance regression: the former destination suffix scans took
    // 38 seconds for this 120k input. Ten seconds leaves generous CI headroom.
    const nestedDestination = '[A](' + 'x]('.repeat(30000) + ')'.repeat(30001);
    for (const [suffix, expected] of [
      ['', {text:'A', lines:['A'], warnings:[], imageCount:0}],
      [' B  \nC', {text:'A BC', lines:['A B','C'], warnings:[], imageCount:0}],
    ]) {
      const start = performance.now();
      const actual = await inspect(moon, nestedDestination + suffix);
      const elapsedMs = performance.now() - start;
      rows.push({name:'large-nested-destination' + (suffix ? '-hardbreak' : '-single'), regression:true, moon:actual, expected, elapsedMs});
      if (elapsedMs > 10000) throw new Error('nested destination performance budget exceeded');
      if (JSON.stringify(actual) !== JSON.stringify(expected)) throw new Error('nested destination output changed');
    }
    upstream.terminate(); moon.terminate();
    return rows;
  }, baselineWorker);
  for (const row of rows.filter(r => !r.baselineOnly && !r.baselineTransition && !r.regression)) for (const side of ['upstream','moon']) {
    assert.equal(row[side].text, row.text, `${row.name}: ${side} text`);
    assert.deepEqual(row[side].lines, row.lines, `${row.name}: ${side} lines`);
  }
  for (const row of rows.filter(r => r.regression)) assert.deepEqual(row.moon, row.expected, `${row.name}: regression`);
  for (const row of rows.filter(r => r.elapsedMs !== undefined)) console.log(`${row.name}: ${row.elapsedMs.toFixed(1)} ms (budget 10000 ms)`);
  console.log(`Additional boundary/effect regressions: ${rows.filter(r => r.regression).length}`);
  const scoped = rows.filter(r => !r.baselineOnly && !r.baselineTransition && !r.regression), legacy = rows.filter(r => r.baselineOnly);
  for (const row of legacy) assert.deepEqual(row.moon, row.baseline, `${row.name}: legacy text/line grouping`);
  console.log(`Fixed upstream and MoonBit: ${scoped.length}/${scoped.length} scoped cases passed`);
  console.log(`Legacy baseline preservation: ${legacy.length}/${legacy.length}; not counted as upstream parity`);
  for (const row of legacy) console.log(JSON.stringify(row));
  for (const row of rows.filter(r => r.baselineTransition)) {
    assert.deepEqual(row.baseline, {text:'A *B', lines:['A *B'], warnings:[], imageCount:0});
    assert.deepEqual(row.moon, {text:'A*B', lines:['A','*B'], warnings:[], imageCount:0});
    assert.deepEqual(row.upstream, {text:'*AB', lines:['*A','B'], warnings:[], imageCount:0});
    console.log(`Known pre-existing emphasis grouping difference, not parity: ${JSON.stringify(row)}`);
  }
} finally {
  if (browser) await browser.close();
  await new Promise(ok => server.close(ok));
}
