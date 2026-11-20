import { createHash } from 'node:crypto';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import { extname, resolve, sep } from 'node:path';
import { BdfDocument, BufferSource, decodeObject, decodeTextIndex, extractContent, TextSearch } from '@bdfkit/core';
import { chromium } from 'playwright';
import { PNG } from 'pngjs';
import { zip } from '../../site/benchmark-fixtures.mjs';

const rel = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
const ns = `xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"
  xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="${rel}"`;
const relationships = (...entries) =>
  `<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">${entries.map(
    ([id, type, target]) => `<Relationship Id="${id}" Type="${rel}/${type}" Target="${target}"/>`,
  ).join('')}</Relationships>`;
const transform = (x, y, w, h) =>
  `<a:xfrm><a:off x="${x * 12700}" y="${y * 12700}"/>
  <a:ext cx="${w * 12700}" cy="${h * 12700}"/></a:xfrm>`;
const shape = (id, color, text = '', link = '') =>
  `<p:sp><p:nvSpPr><p:cNvPr id="${id}">${link}</p:cNvPr></p:nvSpPr>
    <p:spPr>${transform(0, 0, 85, 85)}<a:prstGeom prst="rect"/>
    <a:solidFill><a:srgbClr val="${color}"/></a:solidFill></p:spPr></p:sp>
    ${text ? `<p:sp><p:nvSpPr><p:cNvPr id="${id + 1}"/></p:nvSpPr>
    <p:spPr>${transform(0, 100, 185, 40)}</p:spPr>
    <p:txBody><a:bodyPr/><a:p><a:r><a:rPr sz="1800"><a:latin typeface="M PLUS 1p"/></a:rPr><a:t>${text}</a:t></a:r></a:p></p:txBody></p:sp>` : ''}`;
const picture = (id, x, y) =>
  `<p:pic><p:nvPicPr><p:cNvPr id="${id}"/></p:nvPicPr><p:blipFill><a:blip r:embed="image"/>
    </p:blipFill><p:spPr>${transform(x, y, 30, 30)}</p:spPr></p:pic>`;
const drawing = (type, body, flags = '') =>
  `<p:${type} ${ns} ${flags}><p:cSld><p:spTree>${body}</p:spTree></p:cSld></p:${type}>`;

function fixture({ distinctMasters = false, broken = false } = {}) {
  const png = new PNG({ width: 2, height: 2 });
  png.data.set(Array.from({ length: 4 }, () => [0, 128, 0, 255]).flat());
  const ids = [1, 2, 3];
  const masters = distinctMasters ? [1, 2] : [1];
  return zip([
    ['_rels/.rels', relationships(['root', 'officeDocument', 'ppt/presentation.xml'])],
    ['ppt/presentation.xml', `<p:presentation ${ns}><p:sldIdLst>
      ${ids.map(i => `<p:sldId id="${255 + i}" r:id="s${i}"/>`).join('')}
      </p:sldIdLst><p:sldSz cx="2540000" cy="2540000"/></p:presentation>`],
    ['ppt/_rels/presentation.xml.rels', relationships(...ids.map(i => [`s${i}`, 'slide', `slides/slide${i}.xml`]))],
    ['ppt/slides/slide1.xml', drawing('sld', shape(1, 'FF0000', 'First slide', '<a:hlinkClick r:id="next"/>') + picture(3, 120, 0))],
    ['ppt/slides/slide2.xml', drawing('sld', shape(1, 'F0F000', 'Hidden slide'), 'show="0"')],
    ['ppt/slides/slide3.xml', broken ? '<p:sld' : drawing('sld', shape(1, '0000FF', 'Second slide') + picture(3, 120, 0))],
    ...[1, 3].map(i => [
      `ppt/slides/_rels/slide${i}.xml.rels`,
      relationships(
        ['layout', 'slideLayout', `../slideLayouts/layout${i === 3 && distinctMasters ? 2 : 1}.xml`],
        ['image', 'image', '../media/shared.png'],
        ['next', 'slide', 'slide3.xml'],
      ),
    ]),
    ...masters.flatMap(i => [
      [`ppt/slideLayouts/layout${i}.xml`, drawing('sldLayout', '')],
      [`ppt/slideLayouts/_rels/layout${i}.xml.rels`, relationships(['master', 'slideMaster', `../slideMasters/master${i}.xml`])],
      [`ppt/slideMasters/master${i}.xml`, drawing('sldMaster', picture(i, 120, 60 * i))],
      [`ppt/slideMasters/_rels/master${i}.xml.rels`, relationships(['image', 'image', '../media/shared.png'])],
    ]),
    ['ppt/media/shared.png', PNG.sync.write(png)],
  ]);
}

const root = resolve('_build/pages');
const native = await readFile(resolve(root, 'native_converter_worker.js'), 'utf8');
const entry = /^ +const [^=\n]+ = \w+pptx__read__xml\(self\.package, slide\.part\);$/gm;
assert.equal([...native.matchAll(entry)].length, 1, 'locatable slide body conversion entry');
const traced = native.replace(entry, 'selfGlobal.postMessage({slideEntry:page_index,at:performance.timeOrigin+performance.now()});\n$&');
assert.ok(process.env.BDF_PPTX_REFERENCE_WORKER, 'BDF_PPTX_REFERENCE_WORKER must point to the fixed main worker');
const reference = await readFile(process.env.BDF_PPTX_REFERENCE_WORKER);
// Release JS worker from main a3ca4620169b9dca89982373653d1063312b0f30.
assert.equal(createHash('sha256').update(reference).digest('hex'),
  '3bc2c6802fde0fe3e1d22cb6d3ccb7f4a68bce74cd66d2618cc05abff1bb402c');
const contentTypes = { '.js': 'text/javascript', '.html': 'text/html', '.css': 'text/css',
  '.wasm': 'application/wasm' };
const server = createServer(async (req, res) => {
  try {
    const pathname = decodeURIComponent(new URL(req.url, 'http://localhost').pathname);
    const file = resolve(root, '.' + pathname + (pathname.endsWith('/') ? 'index.html' : ''));
    if (!file.startsWith(root + sep)) throw new Error('outside site');
    const body = pathname === '/native_converter_worker.js' ? 'const selfGlobal=globalThis;\n' + traced
      : pathname === '/batch-reference.js' ? reference : await readFile(file);
    res.setHeader('content-type', contentTypes[extname(file)] ?? 'application/octet-stream');
    res.end(body);
  } catch {
    res.writeHead(404).end();
  }
});
await new Promise((resolve, reject) => {
  server.once('error', reject);
  server.listen(0, '127.0.0.1', resolve);
});
let browser;
try {
  browser = await chromium.launch({ executablePath: process.env.BDF_CHROMIUM });
  const page = await browser.newPage();
  const errors = [];
  page.on('pageerror', error => errors.push(String(error)));
  await page.addInitScript(() => {
    window.pptxTrace = [];
    window.doneCount = 0;
    const dispatch = EventTarget.prototype.dispatchEvent;
    EventTarget.prototype.dispatchEvent = function (event) {
      if (event.type === 'conversiondone') window.doneCount++;
      return dispatch.call(this, event);
    };
    const WorkerClass = window.Worker;
    window.Worker = class extends WorkerClass {
      constructor(...args) {
        super(...args);
        this.addEventListener('message', ({ data }) => {
          if (data?.id === 1000000) window.prefixResult = { ok: data.ok, entries: window.prefixEntries.slice() };
          if (Number.isInteger(data?.slideEntry)) {
            if (window.prefixResult === null) window.prefixEntries.push(data.slideEntry);
            pptxTrace.push(data);
            if (window.dropReplacement) {
              const transfer = new DataTransfer();
              transfer.items.add(window.dropReplacement);
              window.dropReplacement = null;
              document.dispatchEvent(new DragEvent('drop', { dataTransfer: transfer, bubbles: true }));
            }
          }
        });
      }
      postMessage(request, ...args) {
        if (request?.type === 'page' && window.injectPrefix) {
          // Exercise a caller requesting the last slide or finishing right after open.
          // Queue it ahead of the site's first page. Drop the new file on its first slide entry.
          const type = window.injectPrefix;
          window.injectPrefix = null;
          super.postMessage({ type, stream: request.stream, index: 4, id: 1000000 });
          window.dropReplacement = window.nextFile;
        }
        return super.postMessage(request, ...args);
      }
    };
    const draw = CanvasRenderingContext2D.prototype.drawImage;
    CanvasRenderingContext2D.prototype.drawImage = function (...args) {
      const result = draw.apply(this, args);
      const frame = this.canvas.closest('div[data-bdf-page]');
      if (!frame || !this.canvas.width || !this.canvas.height) return result;
      const rgb = Array.from(this.getImageData(2, 2, 1, 1).data.slice(0, 3)).join(',');
      const index = Number(frame.dataset.bdfPage);
      if (rgb === (index === 0 ? '255,0,0' : '0,0,255')) {
        const pending = !!this.canvas.closest('[data-bdf-preview-pending]');
        const at = performance.timeOrigin + performance.now();
        const image = [...this.getImageData(Math.floor(this.canvas.width * 0.68), 2, 1, 1).data];
        pptxTrace.push({ paint: index, pending, at, image });
        window.onPptxPaint?.(index, pending);
      }
      return result;
    };
  });
  await page.goto(`http://127.0.0.1:${server.address().port}/viewer/?file=upstream-demo.bdf`);
  await page.waitForFunction(() => document.querySelector('#download')?.download === 'upstream-demo.bdf');
  const shared = fixture();
  await page.locator('#file').setInputFiles({ name: 'two-slides.pptx', mimeType: 'application/zip', buffer: shared });
  await page.getByRole('button', { name: 'フォントなしで続ける' }).click();
  await page.waitForFunction(() => {
    const download = document.querySelector('#download');
    return download.download === 'two-slides.bdf' && !download.hidden;
  });
  await page.locator('div[data-bdf-page="1"]').scrollIntoViewIfNeeded();
  await page.waitForFunction(() => pptxTrace.some(event => event.paint === 1));
  const { trace, bdf, summary } = await page.evaluate(async () => ({
    trace: pptxTrace.slice(),
    bdf: Array.from(new Uint8Array(await (await fetch(document.querySelector('#download').href)).arrayBuffer())),
    summary: document.querySelector('#document-meta').textContent,
  }));
  const entries = trace.filter(event => 'slideEntry' in event);
  const firstPaint = trace.find(event => event.paint === 0 && event.pending);
  assert.deepEqual(entries.map(event => event.slideEntry), [0, 1]);
  assert.ok(firstPaint && entries[0].at <= firstPaint.at && firstPaint.at < entries[1].at, JSON.stringify(trace));
  assert.ok(trace.find(event => event.paint === 1).at >= entries[1].at, JSON.stringify(trace));
  assert.deepEqual(firstPaint.image, [0, 128, 0, 255], 'the first canvas contains the shared image');
  console.log('PASS: real slide 0 canvas paint before slide 1 conversion, then slide 1 canvas paint');

  const doc = await BdfDocument.open(new BufferSource(Uint8Array.from(bdf)));
  const view = doc.manifest.views[0];
  assert.equal(view.pages.length, 2);
  assert.equal(view.pages[0].layers.find(layer => layer.role === 'master').obj,
    view.pages[1].layers.find(layer => layer.role === 'master').obj);
  assert.equal(doc.manifest.parts.filter(part => part.t === 'img').length, 1);
  const body = view.pages[0].layers.find(layer => layer.role === 'body');
  const links = extractContent(decodeObject(await doc.part(body.obj)), () => undefined).links;
  assert.deepEqual(links.map(link => link.url), ['#page=2']);
  const search = new TextSearch(decodeTextIndex(await doc.part(view.textIndex)));
  assert.equal(search.search('First slide')[0].segments[0].a, 0);
  assert.equal(search.search('Second slide')[0].segments[0].a, 1);
  assert.equal(search.search('Hidden slide').length, 0);

  for (const [sample, name] of [
    ['basic.docx', 'word.pptx'], ['basic.pptx', 'power.pdf'], ['upstream-demo.pdf', 'pdf.pptx'],
  ]) {
    const before = await page.evaluate(() => doneCount);
    const input = await readFile(resolve(root, 'samples', sample));
    await page.locator('#file').setInputFiles({ name, mimeType: 'application/octet-stream', buffer: input });
    await page.waitForFunction(expected => {
      const download = document.querySelector('#download');
      return download.download === expected && !download.hidden && !document.querySelector('#file').disabled;
    }, name.replace(/\.[^.]+$/, '.bdf'));
    const bytes = await page.evaluate(async () => [...new Uint8Array(await
      (await fetch(document.querySelector('#download').href)).arrayBuffer())]);
    const completed = await BdfDocument.open(new BufferSource(Uint8Array.from(bytes)));
    assert.ok(completed.manifest.views.length);
    const expected = await page.evaluate(async ({ name, data }) => {
      const { bdf_create_native_converter } = await import('/browser.js');
      const reference = bdf_create_native_converter('/batch-reference.js');
      try { return [...(await reference.convert(Uint8Array.from(data), { name })).bdf]; }
      finally { reference.terminate(); }
    }, { name, data: [...input] });
    assert.ok(Buffer.from(bytes).equals(Buffer.from(expected)), 'wrong completed download for ' + name);
    assert.equal(await page.evaluate(() => doneCount), before + 1);
  }

  for (const type of ['page', 'finish']) {
    const name = 'replacement-' + type + '.pptx';
    const before = await page.evaluate(({ name, type, data }) => {
      window.nextFile = new File([Uint8Array.from(data)], name);
      window.prefixResult = null;
      window.prefixEntries = [];
      window.injectPrefix = type;
      window.published = [];
      document.addEventListener('bdf:document', event => {
        if (event.detail?.name) window.published.push(event.detail.name);
      }, { signal: (window.cancelProbe = new AbortController()).signal });
      return window.doneCount;
    }, { type, name, data: [...shared] });
    await page.locator('#file').setInputFiles({ name: 'obsolete.pptx', mimeType: 'application/zip',
      buffer: await readFile(resolve(root, 'samples/features.pptx')) });
    await page.waitForFunction(expected => document.querySelector('#download').download === expected &&
      !document.querySelector('#download').hidden, name.replace('.pptx', '.bdf'));
    assert.deepEqual(await page.evaluate(() => prefixResult), { ok: true, entries: [0, 1, 2, 3, 4] });
    assert.deepEqual(await page.evaluate(() => {
      cancelProbe.abort();
      return published.filter(name => name === 'obsolete.pptx' || name.startsWith('replacement-')).slice(-1);
    }), [name]);
    assert.equal(await page.evaluate(() => published.includes('obsolete.pptx')), false);
    assert.equal(await page.evaluate(() => doneCount), before + 1);
  }

  // Two copies of the self-authored bar chart with different series values.
  const charts = await readFile(new URL('./two-chart-slides.pptx', import.meta.url));
  const chartResults = await page.evaluate(async data => {
    const { bdf_create_native_converter } = await import('/browser.js');
    const current = bdf_create_native_converter('/native_converter_worker.js');
    const reference = bdf_create_native_converter('/batch-reference.js');
    try {
      const input = Uint8Array.from(data);
      const options = { name: 'charts.pptx' };
      const opened = await current.open(input, { ...options, progressivePreview: true });
      const preview = await current.page(opened.stream, 1);
      const whole = await current.finish(opened.stream);
      const batch = await reference.convert(input, options);
      return [[...preview.bdf], [...whole.bdf], [...batch.bdf]];
    } finally {
      current.terminate();
      reference.terminate();
    }
  }, [...charts]);
  const [previewBytes, wholeBytes, batchBytes] = chartResults.map(bytes => Buffer.from(bytes));
  assert.ok(wholeBytes.equals(batchBytes), 'the canonical chart pages match the fixed batch worker');
  const preview = await BdfDocument.open(new BufferSource(previewBytes));
  const whole = await BdfDocument.open(new BufferSource(wholeBytes));
  assert.equal(preview.manifest.views.find(view => view.id === 'slides').pages.length, 1);
  assert.equal(whole.manifest.views.find(view => view.id === 'slides').pages.length, 2);
  const [firstChart, secondChart] = whole.manifest.tables;
  assert.deepEqual(whole.manifest.tables.map(({ id, page }) => [id, page]), [['chart-1', 1], ['chart-2', 2]]);
  assert.notEqual(firstChart.part, secondChart.part);
  assert.deepEqual(preview.manifest.tables, [{ ...secondChart, page: 1 }]);
  const parquet = await preview.part(secondChart.part);
  assert.equal(Buffer.from(parquet.subarray(0, 4)).toString(), 'PAR1');
  assert.deepEqual(parquet, await whole.part(secondChart.part));
  console.log('PASS: standalone chart on local page 1, canonical page 2 and identical Parquet');

  const distinct = fixture({ distinctMasters: true });
  const broken = fixture({ broken: true });
  const font = await readFile('site/form/fonts/MPLUS1p-Regular.ttf');
  const result = await page.evaluate(async ({ shared, distinct, broken, font, downloaded, downloadSummary }) => {
    const { bdf_create_native_converter, bdf_create_viewer } = await import('/browser.js');
    const current = bdf_create_native_converter('/native_converter_worker.js');
    const previous = bdf_create_native_converter('/batch-reference.js');
    const sameBytes = (a, b) => a.length === b.length && a.every((value, i) => value === b[i]);
    const sameResult = (a, b) => sameBytes(a.bdf, b.bdf) && a.format === b.format &&
      a.summary === b.summary && a.protected === b.protected &&
      JSON.stringify(a.warnings) === JSON.stringify(b.warnings);
    const verify = (condition, message) => { if (!condition) throw new Error(message); };
    const rejects = async (promise, expected) => {
      try { await promise; } catch (error) {
        verify(error.message.includes(expected), error.message);
        return;
      }
      throw new Error('expected rejection: ' + expected);
    };
    try {
      await Promise.all([current.ready, previous.ready]);
      verify(current.progressivePptx, 'missing PowerPoint preview capability');
      for (const data of [shared, distinct, broken]) {
        const input = Uint8Array.from(data);
        const options = { name: 'two-slides.ppsx' };
        const preview = { ...options, progressivePreview: true };
        if (data === broken) {
          const open = await current.open(input, preview);
          await current.page(open.stream, 0);
          await rejects(current.page(open.stream, 1), 'pptx:');
          await rejects(current.page(open.stream, 0), 'no conversion');
          const immediate = await current.open(input, preview);
          await rejects(current.finish(immediate.stream), 'pptx:');
          await rejects(current.finish(immediate.stream), 'no conversion');
          continue;
        }
        const batch = await previous.convert(input, options);
        verify(batch.warnings.length > 0, 'fixture must exercise warnings');
        verify(sameResult(await current.convert(input, preview), batch), 'batch changed');
        if (data === shared) {
          verify(sameBytes(batch.bdf, downloaded) && downloadSummary === batch.summary, 'UI download differs from the batch');
        }
        const eager = await current.open(input, options);
        verify(eager.pages === 2 && sameResult(eager, batch), 'legacy open changed');
        await current.close(eager.stream);
        for (const order of [[], [0], [0, 1], [1, 0, 1]]) {
          const opened = await current.open(input, preview);
          verify(opened.pages === 2 && opened.warnings.length === 0 && !opened.summary &&
            opened.bdf.length < batch.bdf.length, 'open did not return a provisional outline');
          if (order[0] === 1) {
            const [a, , b] = await Promise.all(order.map(index => current.page(opened.stream, index)));
            verify(sameBytes(a.bdf, b.bdf), 'overlapping requests changed a slide');
          } else {
            for (const index of order) await current.page(opened.stream, index);
          }
          verify(sameResult(await current.finish(opened.stream), batch), 'stream finish differs for ' + order);
          await rejects(current.page(opened.stream, 0), 'no conversion');
        }
        for (const pages of ['2,1-2', '1', '2', '99']) {
          const selectedOptions = { ...preview, pages, params: { title: 'Selected' } };
          const batch = await previous.convert(input, selectedOptions);
          const opened = await current.open(input, selectedOptions);
          if (pages === '99') {
            verify(!opened.pages && opened.stream === undefined && sameResult(opened, batch), 'empty selection fallback changed');
          } else {
            verify(opened.pages === (pages === '2,1-2' ? 2 : 1), 'page selection changed');
            await current.page(opened.stream, 0);
            verify(sameResult(await current.finish(opened.stream), batch), 'selected finish changed');
          }
        }
        const closed = await current.open(input, preview);
        await rejects(current.page(closed.stream, -1), 'invalid PowerPoint slide index');
        await current.page(closed.stream, 0);
        await current.close(closed.stream);
        await current.close(closed.stream);
        await rejects(current.finish(closed.stream), 'no conversion');
      }

      const input = Uint8Array.from(shared);
      const fontOptions = {
        name: 'two-slides.pptx', progressivePreview: true,
        fontFiles: [{ name: 'MPLUS1p-Regular.ttf', bytes: Uint8Array.from(font) }],
      };
      const fontBatch = await previous.convert(input, fontOptions);
      const withFont = await current.open(input, fontOptions);
      const firstWithFont = await current.page(withFont.stream, 0);
      verify(sameResult(await current.finish(withFont.stream), fontBatch), 'embedded-font finish changed');
      const batch = await previous.convert(input, { name: 'two-slides.pptx' });
      const host = document.createElement('div');
      host.style.cssText = 'width:250px;height:250px;position:fixed;top:0;left:0;z-index:999';
      document.body.append(host);
      const viewer = bdf_create_viewer(host, { workerUrl: '/render_worker.js' });
      const oldStreams = [];
      const finishing = [];
      const open = current.open;
      current.open = async (...args) => {
        const result = await open(...args);
        oldStreams.push(result.stream);
        return result;
      };
      const finish = current.finish;
      current.finish = stream => {
        finishing.push(stream);
        return finish(stream);
      };
      const close = current.close;
      let closed;
      const closeObserved = new Promise(resolve => { closed = resolve; });
      current.close = async stream => {
        await close(stream);
        if (stream === oldStreams[0]) closed();
      };
      try {
        let replacement;
        const switched = new Promise(resolve => {
          window.onPptxPaint = (index, pending) => {
            if (index !== 0 || !pending || replacement) return;
            replacement = viewer.open({ kind: 'buffer', buffer: batch.bdf.slice().buffer });
            resolve(replacement);
          };
        });
        const options = { name: 'obsolete.pptx', progressivePreview: true,
          onPreviewComplete: () => { throw new Error('replaced preview completed'); } };
        const opened = viewer.openFile(current, input, options);
        const deadline = AbortSignal.timeout(10_000);
        const timeout = new Promise((_, reject) =>
          deadline.addEventListener('abort', () => reject(Error('timed out waiting for document switch')), { once: true }));
        await Promise.race([Promise.all([opened, switched, closeObserved]), timeout]);
        verify(!finishing.includes(oldStreams[0]), 'old stream finished after document switch');
        await rejects(current.page(oldStreams[0], 1), 'no conversion');
        verify((await viewer.find('Second slide')).total === 1, 'replacement is not searchable');
      } finally {
        delete window.onPptxPaint;
        viewer.destroy();
        host.remove();
      }
      return [...firstWithFont.bdf];
    } finally {
      current.terminate();
      previous.terminate();
    }
  }, { shared: [...shared], distinct: [...distinct], broken: [...broken], font: [...font], downloaded: bdf, downloadSummary: summary });
  const firstWithFont = await BdfDocument.open(new BufferSource(Uint8Array.from(result)));
  assert.ok(firstWithFont.manifest.parts.some(part => part.t === 'font'), 'the provisional slide carries its embedded font');
  assert.deepEqual(errors, []);
  console.log('PASS: fixed main worker comparison, renamed DOCX/PDF/PPTX downloads, replacement during reverse page and early finish');
  console.log('PASS: eager compatibility, complete BDF and warnings, partial/reversed requests, selection, failure, close and document switch');
} finally {
  await browser?.close();
  await new Promise(resolve => server.close(resolve));
}
