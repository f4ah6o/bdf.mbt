// Run against a built site. The optional reference is the original native Worker.
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import { extname, resolve, sep } from 'node:path';
import { chromium } from 'playwright';
import { BdfDocument, BufferSource, extractContent } from '@bdfkit/core';

const root = resolve('_build/pages');
const native = await readFile(resolve(root, 'native_converter_worker.js'), 'utf8');
const reference = await readFile(
  process.env.BDF_REFERENCE_WORKER ?? resolve(root, 'native_converter_worker.js'),
  'utf8',
);
function instrument(source, smallBudget, trace) {
  if (smallBudget) {
    const limit = 'collector.budget.reused >= 134217728';
    assert.ok(source.includes(limit), 'shared extraction budget');
    source = source.replace(limit, 'collector.budget.reused >= 0');
  }
  if (trace) {
    const entry = /^function \w+graphics__page__parts_2einner\(self, page, [^\n]+\{$/m;
    assert.match(source, entry);
    source = source.replace(
      entry,
      '$&\nselfGlobal.postMessage({pdfEntry:Number(page.reference._0),at:performance.timeOrigin+performance.now()});',
    );
    source = 'const selfGlobal=globalThis;\n' + source;
  }
  return source;
}

function fixture(repeat) {
  const stream = (content, dict = '') =>
    `<</Length ${content.length} ${dict}>>\nstream\n${content}\nendstream`;
  const text = (id, y, value) =>
    `/Span <</MCID ${id}>> BDC BT /F1 12 Tf 15 ${y} Td (${value}) Tj ET EMC`;
  const common = 'q 1 0 0 rg ' + '0 0 200 200 re f '.repeat(160) + 'Q ';
  const objects = [
    '<</Type /Catalog /Pages 2 0 R /StructTreeRoot 5 0 R>>',
    '<</Type /Pages /Count 2 /Kids [3 0 R 12 0 R] /MediaBox [0 0 200 200]>>',
    '<</Type /Page /Parent 2 0 R /StructParents 0 /Contents 4 0 R /Resources <</Font <</F1 11 0 R>>>>>>',
    stream(
      [
        common,
        text(2, 180, 'Heading'),
        text(0, 140, 'First item'),
        text(1, 100, 'Second item'),
      ].join(' '),
    ),
    '<</Type /StructTreeRoot /K [14 0 R 6 0 R] /ParentTree <</Nums [0 [8 0 R 10 0 R 15 0 R]]>>>>',
    '<</Type /StructElem /S /L /P 5 0 R /K [7 0 R 9 0 R]>>',
    '<</Type /StructElem /S /LI /P 6 0 R /K 8 0 R>>',
    '<</Type /StructElem /S /Span /P 7 0 R /Pg 3 0 R /K 0>>',
    '<</Type /StructElem /S /LI /P 6 0 R /K 10 0 R>>',
    '<</Type /StructElem /S /Span /P 9 0 R /Pg 3 0 R /K 1>>',
    '<</Type /Font /Subtype /Type1 /BaseFont /Helvetica>>',
    '<</Type /Page /Parent 2 0 R /Contents 13 0 R /Resources <</XObject <</Form 16 0 R>>>>>>',
    stream((repeat ? common : '') + '/Form Do'),
    '<</Type /StructElem /S /H2 /P 5 0 R /K 15 0 R>>',
    '<</Type /StructElem /S /Span /P 14 0 R /Pg 3 0 R /K 2>>',
    stream(
      '0 0 1 rg 0 0 80 80 re f',
      '/Type /XObject /Subtype /Form /BBox [0 0 100 100] /Group <</S /Transparency /I true>>',
    ),
  ];
  let pdf = '%PDF-1.7\n';
  const offsets = objects.map((object, i) => {
    const start = pdf.length;
    pdf += `${i + 1} 0 obj\n${object}\nendobj\n`;
    return start;
  });
  const xref = pdf.length;
  pdf += `xref\n0 ${objects.length + 1}\n0000000000 65535 f \n`;
  for (const offset of offsets) pdf += String(offset).padStart(10, '0') + ' 00000 n \n';
  return Buffer.from(
    pdf + `trailer\n<</Root 1 0 R /Size ${objects.length + 1}>>\nstartxref\n${xref}\n%%EOF\n`,
  );
}

const server = createServer(async (req, res) => {
  try {
    const name = decodeURIComponent(new URL(req.url, 'http://localhost').pathname);
    const path = resolve(root, '.' + name + (name.endsWith('/') ? 'index.html' : ''));
    if (!path.startsWith(root + sep)) throw new Error('outside site');
    const body =
      name === '/native_converter_worker.js'
        ? instrument(native, true, true)
        : name === '/reference.js'
          ? instrument(reference, true, false)
          : await readFile(path);
    res.setHeader(
      'content-type',
      { '.js': 'text/javascript', '.html': 'text/html', '.css': 'text/css' }[extname(path)] ??
        'application/octet-stream',
    );
    res.end(body);
  } catch {
    res.writeHead(404);
    res.end();
  }
});
await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
let browser;
try {
  browser = await chromium.launch({ executablePath: process.env.BDF_CHROMIUM });
  const page = await browser.newPage();
  await page.addInitScript(() => {
    window.trace = [];
    window.firstParts = [];
    const WorkerClass = window.Worker;
    window.Worker = class extends WorkerClass {
      constructor(...args) {
        super(...args);
        this.requests = new Map();
        this.addEventListener('message', ({ data }) => {
          if (data?.pdfEntry) trace.push(data);
          const req = this.requests.get(data.id);
          if (req?.type === 'page' && req.index === 0 && data.result?.bdf)
            window.firstParts.push(Array.from(data.result.bdf));
          this.requests.delete(data.id);
        });
      }
      postMessage(req, ...rest) {
        if (req.type === 'page') this.requests.set(req.id, req);
        return super.postMessage(req, ...rest);
      }
    };
    const draw = CanvasRenderingContext2D.prototype.drawImage;
    CanvasRenderingContext2D.prototype.drawImage = function (...args) {
      const value = draw.apply(this, args);
      const frame = this.canvas.closest('[data-bdf-page="0"]');
      if (frame && this.canvas.closest('[data-bdf-preview-pending]')) {
        const [r, g, b] = this.getImageData(2, 2, 1, 1).data;
        if (r === 255 && g === 0 && b === 0) {
          const at = performance.timeOrigin + performance.now();
          const event = new Event('copy', { bubbles: true, cancelable: true });
          frame.dispatchEvent(event);
          trace.push({
            paint: at,
            blocked: event.defaultPrevented,
            searchDisabled: document.querySelector('#search').disabled,
          });
        }
      }
      return value;
    };
  });
  await page.goto('http://127.0.0.1:' + server.address().port + '/viewer/?file=upstream-demo.bdf');
  await page.waitForFunction(
    () => document.querySelector('#download')?.download === 'upstream-demo.bdf',
  );
  for (const repeat of [false, true]) {
    const name = repeat ? 'overflow.pdf' : 'success.pdf';
    const pdf = fixture(repeat);
    await page.evaluate(() => {
      trace.length = 0;
      firstParts.length = 0;
    });
    await page.locator('#file').setInputFiles({ name, mimeType: 'application/pdf', buffer: pdf });
    if (!repeat) await page.getByRole('button', { name: 'フォントなしで続ける' }).click();
    await page.waitForFunction(
      (name) =>
        document.querySelector('#download').download === name.replace('.pdf', '.bdf') &&
        !document.querySelector('#download').hidden,
      name,
    );
    const observation = await page.evaluate(
      async ({ data, repeat }) => {
        const observed = trace.slice();
        const { bdf_create_native_converter } = await import('/browser.js');
        const worker = bdf_create_native_converter('/reference.js');
        try {
          const options = { name: 'test.pdf' };
          const input = Uint8Array.from(data);
          const expected = await worker.convert(input, options);
          const bytes = new Uint8Array(
            await (await fetch(document.querySelector('#download').href)).arrayBuffer(),
          );
          const first = document.querySelector('[data-bdf-page="0"]');
          const result = {
            observed,
            same:
              bytes.length === expected.bdf.length && bytes.every((v, i) => v === expected.bdf[i]),
            warnings: expected.warnings,
            summary: document.querySelector('#document-meta').textContent,
            expectedSummary: expected.summary,
            lists: first.querySelectorAll('[role="list"],ul,ol').length,
            content: first.innerText,
          };
          const { bdf_create_viewer, bdf_selection_text } = await import('/browser.js');
          const host = document.createElement('div');
          host.style.cssText = 'width:250px;height:250px';
          document.body.append(host);
          const viewer = bdf_create_viewer(host, { workerUrl: '/render_worker.js' });
          async function semantics(bdf) {
            await viewer.open({ kind: 'buffer', buffer: bdf.slice().buffer });
            const state = await viewer.find('First item');
            await new Promise((resolve, reject) => {
              const timer = setTimeout(() => {
                observer.disconnect();
                reject(new Error('missing text layer'));
              }, 5000);
              const check = () => {
                if (host.querySelector('[data-bdf-page="0"] [data-bdf-ordinal]')) {
                  clearTimeout(timer);
                  observer.disconnect();
                  resolve();
                }
              };
              const observer = new MutationObserver(check);
              observer.observe(host, { subtree: true, childList: true });
              check();
            });
            const layer = host.querySelector('[data-bdf-page="0"] .bdfTextLayer');
            const range = document.createRange();
            range.selectNodeContents(layer);
            const selection = getSelection();
            selection.removeAllRanges();
            selection.addRange(range);
            const value = {
              copy: bdf_selection_text(host),
              matches: state.total,
              headings: [...layer.querySelectorAll('[role="heading"]')].map((h) => h.textContent),
              lists: layer.querySelectorAll('[role="list"]').length,
            };
            selection.removeAllRanges();
            return value;
          }
          try {
            result.referenceSemantics = await semantics(expected.bdf);
            result.actualSemantics = await semantics(bytes);
          } finally {
            viewer.destroy();
            host.remove();
          }
          result.firstPart = window.firstParts[0];
          return result;
        } finally {
          worker.terminate();
        }
      },
      { data: [...pdf], repeat },
    );
    const { observed, same, warnings, summary, expectedSummary } = observation;
    const entries = observed.filter((x) => x.pdfEntry);
    const first = observed.find((x) => x.paint);
    assert.deepEqual(
      entries.map((x) => x.pdfEntry),
      [3, 12],
      JSON.stringify(observation),
    );
    assert.ok(
      first?.blocked &&
        first.searchDisabled &&
        entries[0].at <= first.paint &&
        first.paint <= entries[1].at,
      JSON.stringify(observation),
    );
    assert.ok(same, 'completed download differs from batch');
    assert.equal(summary, expectedSummary);
    assert.equal(
      warnings.some((x) => x.includes('objects are drawn too many times')),
      repeat,
      JSON.stringify(observation),
    );
    const part = await BdfDocument.open(new BufferSource(Uint8Array.from(observation.firstPart)));
    const object = await part.ensure(part.manifest.views[0].pages[0].layers[0].obj);
    const initial = extractContent(object, (h) => part.objectSync(h));
    assert.ok(initial.nodes.some((node) => node.kind === 'heading'));
    assert.ok(!initial.nodes.some((node) => node.kind === 'list'));
    assert.ok(initial.runs.some((run) => run.text.includes('First item')));
    assert.equal(observation.lists, repeat ? 0 : 1);
    assert.deepEqual(observation.referenceSemantics, observation.actualSemantics);
    assert.equal(observation.actualSemantics.matches, 1);
    assert.match(observation.actualSemantics.copy, /Second item/);
    console.log(
      name,
      JSON.stringify({ observed, summary, warnings, semantics: observation.actualSemantics }),
    );
  }
  const api = await page.evaluate(
    async (data) => {
      const { bdf_create_native_converter } = await import('/browser.js');
      const current = bdf_create_native_converter('/native_converter_worker.js');
      const reference = bdf_create_native_converter('/reference.js');
      const input = Uint8Array.from(data);
      const equal = (a, b) => a.length === b.length && a.every((value, i) => value === b[i]);
      const result = {};
      try {
        const opts = { name: 'selected.pdf', pages: '1' };
        const old = await reference.open(input, opts);
        const legacy = await current.open(input, opts);
        result.legacy =
          equal(legacy.bdf, old.bdf) &&
          legacy.summary === old.summary &&
          JSON.stringify(legacy.warnings) === JSON.stringify(old.warnings);
        const opened = await current.open(input, { ...opts, progressivePreview: true });
        const [a, b] = await Promise.all([
          current.page(opened.stream, 0),
          current.page(opened.stream, 0),
        ]);
        result.repeated = equal(a.bdf, b.bdf);
        const final = await current.finish(opened.stream);
        result.unselectedWarning =
          equal(final.bdf, old.bdf) &&
          final.warnings.length > 0 &&
          JSON.stringify(final.warnings) === JSON.stringify(old.warnings);
        const all = await current.open(input, { name: 'all.pdf', progressivePreview: true });
        await Promise.all([current.page(all.stream, 1), current.page(all.stream, 0)]);
        const expected = await reference.convert(input, { name: 'all.pdf' });
        result.reverse = equal((await current.finish(all.stream)).bdf, expected.bdf);
        const empty = await current.open(input, {
          name: 'empty.pdf',
          pages: '999',
          progressivePreview: true,
        });
        result.empty = empty.pages === 0 && empty.stream === undefined;
        const cancelled = await current.open(input, {
          name: 'cancel.pdf',
          progressivePreview: true,
        });
        await current.page(cancelled.stream, 0);
        await current.close(cancelled.stream);
        await current.close(cancelled.stream);
        result.closed = await current.page(cancelled.stream, 1).then(
          () => false,
          (e) => /no conversion/.test(e.message),
        );
      } finally {
        current.terminate();
        reference.terminate();
      }
      return result;
    },
    [...fixture(true)],
  );
  assert.ok(Object.values(api).every(Boolean), JSON.stringify(api));
  console.log('Worker API', api);

  const races = await page.evaluate(
    async (bytes) => {
      const { bdf_create_native_converter, bdf_create_viewer } = await import('/browser.js');
      const wait = () => {
        let resolve;
        const promise = new Promise((r) => (resolve = r));
        return { resolve, promise };
      };
      const results = [];
      for (const delayed of ['open', 'finish']) {
        const host = document.createElement('div');
        host.style.cssText = 'width:250px;height:250px';
        document.body.append(host);
        const viewer = bdf_create_viewer(host, { workerUrl: '/render_worker.js' });
        const a = bdf_create_native_converter('/native_converter_worker.js');
        const b = bdf_create_native_converter('/native_converter_worker.js');
        const paused = wait(),
          release = wait(),
          bPage = wait(),
          releaseB = wait(),
          done = wait(),
          closedA = wait();
        const calls = { a: [], b: [] };
        function observe(worker, key) {
          for (const op of ['open', 'page', 'finish', 'close']) {
            const original = worker[op];
            worker[op] = async (...args) => {
              if (op === 'close') {
                calls[key].push(['close', args[0]]);
                if (key === 'a') closedA.resolve();
              }
              const result = await original(...args);
              if (op === 'open') calls[key].push(['open', result.stream]);
              if (key === 'a' && op === delayed) {
                paused.resolve();
                await release.promise;
              }
              if (key === 'b' && op === 'page' && args[1] === 0) {
                bPage.resolve();
                await releaseB.promise;
              }
              return result;
            };
          }
        }
        observe(a, 'a');
        observe(b, 'b');
        try {
          await Promise.all([a.ready, b.ready]);
          const input = Uint8Array.from(bytes);
          let oldCompletions = 0;
          const first = viewer.openFile(a, input, {
            name: 'a.pdf',
            progressivePreview: true,
            onPreviewComplete: () => oldCompletions++,
          });
          await paused.promise;
          const next = viewer.openFile(b, input, {
            name: 'b.pdf',
            progressivePreview: true,
            onPreviewComplete: () => done.resolve(),
          });
          await bPage.promise;
          release.resolve();
          await first;
          await closedA.promise;
          const held = host.hasAttribute('data-bdf-preview-pending');
          const locked = (await viewer.find('First item')).total === 0;
          viewer.openFind();
          const searchBar = host.querySelector('[role="search"]');
          const hidden = !searchBar || getComputedStyle(searchBar).display === 'none';
          const bClosedEarly = calls.b.some(([op]) => op === 'close');
          releaseB.resolve();
          await next;
          await done.promise;
          results.push({
            delayed,
            held,
            locked,
            hidden,
            bClosedEarly,
            oldCompletions,
            sameId:
              calls.a.find((x) => x[0] === 'open')[1] === calls.b.find((x) => x[0] === 'open')[1],
            restored:
              !host.hasAttribute('data-bdf-preview-pending') &&
              (await viewer.find('First item')).total === 1,
          });
        } finally {
          release.resolve();
          releaseB.resolve();
          viewer.destroy();
          a.terminate();
          b.terminate();
          host.remove();
        }
      }
      return results;
    },
    [...fixture(false)],
  );
  for (const race of races) {
    assert.ok(
      race.held &&
        race.locked &&
        race.hidden &&
        !race.bClosedEarly &&
        race.oldCompletions === 0 &&
        race.sameId &&
        race.restored,
      JSON.stringify(race),
    );
  }
  console.log('Superseded open and finish', races);
  const encrypted = await readFile(resolve(root, 'samples/pdf-encrypted.pdf'));
  await page.locator('#pdf-password').fill('incorrect');
  await page
    .locator('#file')
    .setInputFiles({ name: 'protected.pdf', mimeType: 'application/pdf', buffer: encrypted });
  await page.waitForFunction(() => !document.querySelector('#pdf-retry').disabled);
  await page.locator('#pdf-password').fill('demo');
  await page.locator('#pdf-retry').click();
  await page.waitForFunction(
    () =>
      document.querySelector('#download').download === 'protected.bdf' &&
      !document.querySelector('#download').hidden,
  );
  console.log('Encrypted PDF retry passed');
} finally {
  await browser?.close();
  server.close();
}
