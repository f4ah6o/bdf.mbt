// Build #241 (b1a082cd) with moon build native_converter_worker --target js --release.
// Set BDF_REFERENCE_WORKER to that bundle before running the acceptance suite.
import { createHash } from 'node:crypto';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import { extname, resolve, sep } from 'node:path';
import { chromium } from 'playwright';
import { BdfDocument, BufferSource, extractContent } from '@bdfkit/core';

const root = resolve('_build/pages');
const native = await readFile(resolve(root, 'native_converter_worker.js'), 'utf8');
assert.ok(
  process.env.BDF_REFERENCE_WORKER,
  'BDF_REFERENCE_WORKER must identify the fixed #241 Worker',
);
const reference = await readFile(process.env.BDF_REFERENCE_WORKER, 'utf8');
assert.equal(
  createHash('sha256').update(reference).digest('hex'),
  'a24ea450d303c3c9cbf894fae5f36205068b7463df892150c4a396a86f79754b',
  '#241 release Worker digest',
);
function instrument(source, smallBudget, trace) {
  if (smallBudget) {
    const limit = 'collector.budget.reused >= 134217728';
    assert.ok(source.includes(limit), 'shared extraction budget');
    source = source.replace(limit, 'collector.budget.reused >= 0');
    const index =
      /^function (\w+pdf__collect__index)\(index, objects, object, budget, page, preserve_pdf_separators\) \{/m;
    assert.match(source, index);
    source = source.replace(
      index,
      (_, name) => `let idxActive=false;
      function ${name}(...args) {
        idxActive=true;
        try {
          const error=${name}_observed(...args);
          if(error) self.postMessage({idxFailure:args[4]+1,message:String(error)});
          return error;
        } finally {idxActive=false}
      }
      function ${name}_observed(index, objects, object, budget, page, preserve_pdf_separators) {`,
    );
    const runLimit = 'self.runs.len >= 4194304';
    assert.ok(source.includes(runLimit));
    source = source.replace(runLimit, 'self.runs.len >= (idxActive ? 4 : 4194304)');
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

function fixture(repeat, manyRuns = false) {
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
    '<</Type /Page /Parent 2 0 R /Contents 13 0 R /Resources <</Font <</F1 11 0 R>> /XObject <</Form 16 0 R>>>>>>',
    stream(
      (repeat ? common : '') +
        '/Form Do ' +
        (manyRuns
          ? Array.from(
              { length: 6 },
              (_, i) => `BT /F1 10 Tf 20 ${180 - i * 16} Td (Row ${i}) Tj ET`,
            ).join(' ')
          : ''),
    ),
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
          : name === '/normal.js'
            ? native
            : name === '/reference-normal.js'
              ? reference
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
          if (data?.pdfEntry || data?.idxFailure) trace.push(data);
          const req = this.requests.get(data.id);
          if (req?.type === 'page' && req.index === 0 && data.result?.bdf)
            window.firstParts.push(Array.from(data.result.bdf));
          this.requests.delete(data.id);
        });
      }
      postMessage(req, ...rest) {
        if (req.type === 'open') this.replaced = false;
        if (req.type === 'replace') this.replaced = true;
        if (this.replaced && req.type === window.failFinal && req.view && req.page === 0) {
          queueMicrotask(() =>
            this.dispatchEvent(
              new MessageEvent('message', {
                data: { id: req.id, ok: false, error: 'injected final ' + req.type },
              }),
            ),
          );
          return;
        }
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
  for (const name of ['success.pdf', 'overflow.pdf', 'index-only.pdf']) {
    const repeat = name === 'overflow.pdf';
    const indexOnly = name === 'index-only.pdf';
    const pdf = fixture(repeat, indexOnly);
    await page.evaluate(() => {
      trace.length = 0;
      firstParts.length = 0;
    });
    await page.locator('#file').setInputFiles({ name, mimeType: 'application/pdf', buffer: pdf });
    if (name === 'success.pdf')
      await page.getByRole('button', { name: 'フォントなしで続ける' }).click();
    await page.waitForFunction(
      (name) =>
        document.querySelector('#download').download === name.replace('.pdf', '.bdf') &&
        !document.querySelector('#download').hidden,
      name,
    );
    const observation = await page.evaluate(
      async ({ data, indexOnly }) => {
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
            if (indexOnly) {
              const normal = bdf_create_native_converter('/normal.js');
              const normalReference = bdf_create_native_converter('/reference-normal.js');
              try {
                const [full, original] = await Promise.all([
                  normal.convert(input, options),
                  normalReference.convert(input, options),
                ]);
                result.normal = {
                  warnings: full.warnings,
                  summary: full.summary,
                  lists: (await semantics(full.bdf)).lists,
                  same:
                    full.bdf.length === original.bdf.length &&
                    full.bdf.every((v, i) => v === original.bdf[i]),
                };
              } finally {
                normal.terminate();
                normalReference.terminate();
              }
            }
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
      { data: [...pdf], indexOnly },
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
    assert.equal(observation.lists, repeat || indexOnly ? 0 : 1);
    assert.deepEqual(
      observed.filter((e) => e.idxFailure).map((e) => e.idxFailure),
      repeat || indexOnly ? [2] : [],
    );
    if (indexOnly) {
      assert.deepEqual(observation.normal, {
        warnings: [],
        summary: '2 page(s), 0 shared prefix(es) saving 0 bytes',
        lists: 1,
        same: true,
      });
      assert.equal(summary, observation.normal.summary);
      assert.deepEqual(warnings, ['text index: bdf: too many text runs']);
    }
    assert.deepEqual(observation.referenceSemantics, observation.actualSemantics);
    assert.equal(observation.actualSemantics.matches, 1);
    assert.match(observation.actualSemantics.copy, /Second item/);
    console.log(
      name,
      JSON.stringify({
        observed,
        summary,
        warnings,
        normal: observation.normal,
        semantics: observation.actualSemantics,
      }),
    );
  }
  // Change the real site viewer only after replace succeeds and a real bitmap returns.
  for (const factors of [[1.5], [1.25, 2, 1.5], [null]]) {
    const name = factors[0] === null ? 'resize.pdf' : 'zoom-' + factors.length + '.pdf';
    await page.evaluate((factors) => {
      const dispatch = EventTarget.prototype.dispatchEvent;
      const state = (window.zoomTest = { applied: [], done: 0, published: 0 });
      let installed = false;
      const published = (event) => {
        if (event.detail?.name) state.published++;
      };
      document.addEventListener('bdf:document', published);
      EventTarget.prototype.dispatchEvent = function (event) {
        if (event.type === 'conversionprogress' && !installed) {
          installed = true;
          const viewer = this;
          state.viewer = viewer;
          viewer.stage.style.height = '160px';
          const renderer = viewer.renderer;
          const replace = renderer.replace.bind(renderer),
            page = renderer.page.bind(renderer);
          let final = false;
          const done = () => {
            state.done++;
          };
          viewer.addEventListener('conversiondone', done);
          renderer.replace = async (...args) => {
            const manifest = await replace(...args);
            final = true;
            return manifest;
          };
          renderer.page = async (...args) => {
            const current = final && args[1] === 0 && viewer.stage.querySelector('canvas');
            const bitmap = await page(...args);
            if (
              current &&
              current === viewer.stage.querySelector('canvas') &&
              state.applied.length < factors.length
            ) {
              if (!state.applied.length) {
                viewer.stage.style.height = '160px';
                viewer.stage.scrollTop = 37;
                state.before = viewer.stage.scrollTop;
              }
              const factor = factors[state.applied.length];
              const zoom = document.querySelector('#zoom');
              if (factor === null) viewer.stage.style.height = '355px';
              else {
                zoom.value = String(factor);
                zoom.dispatchEvent(new Event('change'));
              }
              if (factors.length > 1)
                viewer.stage.style.height = (state.applied.length === 1 ? 355 : 170) + 'px';
              state.applied.push(factor);
            }
            return bitmap;
          };
          state.cleanup = () => {
            renderer.replace = replace;
            renderer.page = page;
            viewer.removeEventListener('conversiondone', done);
            document.removeEventListener('bdf:document', published);
            EventTarget.prototype.dispatchEvent = dispatch;
            viewer.stage.style.height = '100%';
          };
        }
        return dispatch.call(this, event);
      };
    }, factors);
    await page
      .locator('#file')
      .setInputFiles({ name, mimeType: 'application/pdf', buffer: fixture(false) });
    await page.waitForFunction(
      (name) =>
        document.querySelector('#download').download === name.replace('.pdf', '.bdf') &&
        !document.querySelector('#download').hidden,
      name,
    );
    const result = await page.evaluate(async () => {
      const { viewer, done, published, before, applied, cleanup } = window.zoomTest;
      try {
        const frame = viewer.stage.querySelector('[data-bdf-page="0"]');
        const after = viewer.stage.scrollTop,
          width = frame.getBoundingClientRect().width;
        const { bdf_selection_text } = await import('/browser.js');
        const range = document.createRange();
        range.selectNodeContents(frame.querySelector('.bdfTextLayer'));
        const selection = getSelection();
        selection.removeAllRanges();
        selection.addRange(range);
        const copy = bdf_selection_text(viewer.host);
        selection.removeAllRanges();
        return {
          done,
          published,
          before,
          after,
          applied,
          width,
          copy,
          ready: frame.dataset.bdfContentReady,
          secondReady: viewer.stage.querySelector('[data-bdf-page="1"]').dataset.bdfContentReady,
          hits: (await viewer.find('First item')).total,
          locked: viewer.host.hasAttribute('data-bdf-preview-pending'),
          exportReady: !document.querySelector('[data-export-run="pdf"]').disabled,
        };
      } finally {
        cleanup();
      }
    });
    assert.deepEqual(result.applied, factors);
    if (factors[0] === null) assert.equal(result.secondReady, 'true');
    assert.equal(result.done, 1);
    assert.equal(result.published, 1);
    assert.equal(result.before, 37);
    assert.equal(result.after, result.before);
    assert.equal(result.width, 300);
    assert.equal(result.ready, 'true');
    assert.equal(result.hits, 1);
    assert.match(result.copy, /First item/);
    assert.ok(!result.locked && result.exportReady);
    console.log('Final rendering during zoom', result);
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
      for (const delayed of ['open', 'finish', 'final bitmap']) {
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
        if (delayed === 'final bitmap') {
          const replace = viewer.renderer.replace.bind(viewer.renderer),
            render = viewer.renderer.page.bind(viewer.renderer);
          let armed = true;
          viewer.renderer.replace = async (...args) => {
            const manifest = await replace(...args);
            if (armed) {
              armed = false;
              viewer.renderer.page = async (...pageArgs) => {
                viewer.renderer.page = render;
                const bitmap = await render(...pageArgs);
                paused.resolve();
                await release.promise;
                return bitmap;
              };
            }
            return manifest;
          };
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
  const viewportResults = await page.evaluate(
    async (bytes) => {
      const { bdf_create_viewer, bdf_create_native_converter } = await import('/browser.js');
      const input = Uint8Array.from(bytes);
      const delay = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
      const results = [];
      for (const mode of ['reattach', 'display:none', 'document hidden', 'destroy', 'replace']) {
        const host = document.createElement('div');
        host.style.cssText = 'position:fixed;top:0;width:260px;height:260px';
        document.body.append(host);
        const viewer = bdf_create_viewer(host, { workerUrl: '/render_worker.js' });
        const converter = bdf_create_native_converter('/normal.js');
        const ready = Promise.withResolvers(),
          finished = Promise.withResolvers(),
          releaseNext = Promise.withResolvers();
        const waitListeners = new Set();
        const viewportObservers = new Set();
        const OriginalResizeObserver = window.ResizeObserver;
        window.ResizeObserver = class extends OriginalResizeObserver {
          observe(element, ...rest) {
            if (element === viewer.stage) viewportObservers.add(this);
            return super.observe(element, ...rest);
          }
          disconnect() {
            viewportObservers.delete(this);
            return super.disconnect();
          }
        };
        const add = document.addEventListener,
          remove = document.removeEventListener;
        document.addEventListener = function (name, fn, ...opts) {
          if (name === 'visibilitychange') {
            waitListeners.add(fn);
            ready.resolve();
          }
          return add.call(this, name, fn, ...opts);
        };
        document.removeEventListener = function (name, fn, ...opts) {
          if (name === 'visibilitychange') waitListeners.delete(fn);
          return remove.call(this, name, fn, ...opts);
        };
        const originalHidden = Object.getOwnPropertyDescriptor(document, 'hidden');
        let final = false,
          suspended = false,
          requests = 0,
          completed = 0,
          done = 0,
          aborted = 0,
          destroyed = false;
        const errors = [];
        viewer.addEventListener('conversiondone', () => done++);
        viewer.addEventListener('error', (e) => {
          e.preventDefault();
          errors.push(e.detail.message);
        });
        const page = viewer.renderer.page.bind(viewer.renderer);
        const replace = viewer.renderer.replace.bind(viewer.renderer);
        viewer.renderer.replace = async (...args) => {
          const result = await replace(...args);
          final = true;
          return result;
        };
        viewer.renderer.page = async (...args) => {
          if (final) requests++;
          const bitmap = await page(...args);
          if (final && !suspended && args[1] === 0) {
            suspended = true;
            if (mode === 'display:none') host.style.display = 'none';
            else if (mode === 'document hidden') {
              Object.defineProperty(document, 'hidden', { configurable: true, value: true });
              document.dispatchEvent(new Event('visibilitychange'));
            } else host.remove();
          }
          return bitmap;
        };
        const restore = () => {
          if (mode === 'document hidden') {
            if (originalHidden) Object.defineProperty(document, 'hidden', originalHidden);
            else delete document.hidden;
            document.dispatchEvent(new Event('visibilitychange'));
          }
          host.style.display = '';
          if (!host.isConnected) document.body.append(host);
        };
        try {
          await converter.ready;
          await viewer.openFile(converter, input, {
            name: 'viewport.pdf',
            progressivePreview: true,
            onPreviewComplete: () => {
              completed++;
              finished.resolve();
            },
            onPreviewFailure: (e) => {
              if (e.name === 'AbortError') aborted++;
              else finished.reject(e);
            },
          });
          await Promise.race([
            ready.promise,
            delay(5000).then(() => {
              throw Error('viewport wait missing: ' + mode);
            }),
          ]);
          const observersWhileWaiting = viewportObservers.size;
          const before = requests;
          await delay(250);
          const growth = requests - before,
            early = completed + done;
          let cleanedOnCancel, requestsAfterDestroy;
          if (mode === 'destroy') {
            viewer.destroy();
            destroyed = true;
            cleanedOnCancel = waitListeners.size === 0 && viewportObservers.size === 0;
            restore();
            await delay(50);
            requestsAfterDestroy = requests - before;
          } else if (mode === 'replace') {
            // Keep the next open pending: the previous viewport wait must already be released.
            const open = converter.open.bind(converter);
            converter.open = async (...args) => {
              await releaseNext.promise;
              return open(...args);
            };
            const next = viewer.openFile(converter, input, {
              name: 'next.pdf',
              progressivePreview: true,
              onPreviewComplete: () => finished.resolve(),
            });
            cleanedOnCancel = waitListeners.size === 0 && viewportObservers.size === 0;
            restore();
            releaseNext.resolve();
            await next;
          } else restore();
          if (!destroyed)
            await Promise.race([
              finished.promise,
              delay(5000).then(() => {
                throw Error('viewport did not resume: ' + mode);
              }),
            ]);
          const frame = host.querySelector('[data-bdf-page="0"]');
          results.push({
            mode,
            growth,
            early,
            completed,
            done,
            aborted,
            cleanedOnCancel,
            waiters: waitListeners.size,
            observersWhileWaiting,
            remainingObservers: viewportObservers.size,
            requestsAfterDestroy,
            errors,
            ready:
              frame?.dataset.bdfContentReady === 'true' && !!frame.querySelector('.bdfTextLayer'),
          });
        } finally {
          releaseNext.resolve();
          if (!destroyed) viewer.destroy();
          restore();
          host.remove();
          converter.terminate();
          window.ResizeObserver = OriginalResizeObserver;
          document.addEventListener = add;
          document.removeEventListener = remove;
        }
      }
      return results;
    },
    [...fixture(false)],
  );
  for (const r of viewportResults) {
    assert.equal(r.growth, 0, JSON.stringify(r));
    assert.equal(r.early, 0);
    assert.equal(r.waiters, 0);
    assert.equal(r.observersWhileWaiting, 1);
    assert.equal(r.remainingObservers, 0);
    if (r.mode === 'destroy') assert.equal(r.requestsAfterDestroy, 0);
    assert.deepEqual(r.errors, []);
    const cancelled = r.mode === 'destroy' || r.mode === 'replace';
    assert.equal(r.aborted, cancelled ? 1 : 0);
    assert.equal(r.completed, cancelled ? 0 : 1);
    assert.equal(r.done, r.mode === 'destroy' ? 0 : 1);
    if (cancelled) assert.ok(r.cleanedOnCancel);
    if (r.mode !== 'destroy') assert.ok(r.ready);
  }
  console.log('Final viewport suspension', viewportResults);
  const encrypted = await readFile(resolve(root, 'samples/pdf-encrypted.pdf'));
  const recovery = await page.evaluate(
    async ({ plain, encrypted }) => {
      const { bdf_create_viewer, bdf_create_native_converter, bdf_selection_text } = await import(
        '/browser.js'
      );
      const host = document.createElement('div');
      host.style.cssText = 'position:fixed;top:0;width:300px;height:300px';
      document.body.append(host);
      const viewer = bdf_create_viewer(host, { workerUrl: '/render_worker.js' });
      const worker = bdf_create_native_converter('/normal.js');
      let complete = 0,
        done = 0;
      viewer.addEventListener('conversiondone', () => done++);
      viewer.addEventListener('error', (e) => e.preventDefault());
      try {
        const original = await worker.convert(Uint8Array.from(plain), { name: 'original.pdf' });
        await viewer.open({ kind: 'buffer', buffer: original.bdf.slice().buffer });
        const before = await viewer.find('First item');
        const failures = [];
        for (const password of ['wrong', 'still-wrong']) {
          try {
            await viewer.openFile(worker, Uint8Array.from(encrypted), {
              name: 'encrypted.pdf',
              password,
              progressivePreview: true,
            });
            throw new Error('accepted bad password');
          } catch (e) {
            failures.push(String(e.message));
          }
        }
        // Abandon the retry and continue using the original selection and index.
        const after = await viewer.find('First item');
        const layer = host.querySelector('.bdfTextLayer');
        const range = document.createRange();
        range.selectNodeContents(layer);
        const selection = getSelection();
        selection.removeAllRanges();
        selection.addRange(range);
        const copy = bdf_selection_text(host);
        selection.removeAllRanges();
        const restored = !host.hasAttribute('data-bdf-preview-pending');
        // Cancel a pending retry by choosing the old BDF before the wrong-password response returns.
        const pending = Promise.withResolvers(),
          release = Promise.withResolvers();
        const open = worker.open.bind(worker);
        worker.open = async (...args) => {
          try {
            return await open(...args);
          } catch (e) {
            pending.resolve();
            await release.promise;
            throw e;
          }
        };
        const retry = viewer
          .openFile(worker, Uint8Array.from(encrypted), {
            name: 'retry.pdf',
            password: 'wrong',
            progressivePreview: true,
          })
          .catch((e) => e.message);
        await pending.promise;
        await viewer.open({ kind: 'buffer', buffer: original.bdf.slice().buffer });
        release.resolve();
        const cancelledMessage = await retry;
        worker.open = open;
        const cancelledRestored =
          !host.hasAttribute('data-bdf-preview-pending') &&
          (await viewer.find('First item')).total === 1;
        const rendering = [];
        for (const op of ['page', 'content']) {
          const replace = viewer.renderer.replace.bind(viewer.renderer);
          const originalMethod = viewer.renderer[op].bind(viewer.renderer);
          viewer.renderer.replace = async (...args) => {
            const manifest = await replace(...args);
            viewer.renderer[op] = async () => {
              throw new Error('injected final ' + op);
            };
            return manifest;
          };
          let rejectPreview;
          const failure = new Promise((resolve, reject) => {
            const timer = setTimeout(() => reject(new Error('no final rendering outcome')), 10000);
            rejectPreview = (message) => {
              clearTimeout(timer);
              resolve(message);
            };
          });
          await viewer.openFile(worker, Uint8Array.from(plain), {
            name: 'final.pdf',
            progressivePreview: true,
            onPreviewComplete: () => complete++,
            onPreviewFailure: (e) => rejectPreview(e.message),
          });
          const message = await failure;
          rendering.push({ op, message, locked: host.hasAttribute('data-bdf-preview-pending') });
          viewer.renderer.replace = replace;
          viewer.renderer[op] = originalMethod;
        }
        return {
          before: before.total,
          after: after.total,
          restored,
          copy,
          failures,
          cancelledMessage,
          cancelledRestored,
          complete,
          done,
          rendering,
        };
      } finally {
        viewer.destroy();
        worker.terminate();
        host.remove();
      }
    },
    { plain: [...fixture(false)], encrypted: [...encrypted] },
  );
  assert.equal(recovery.before, 1);
  assert.equal(recovery.after, 1);
  assert.ok(recovery.restored);
  assert.match(recovery.copy, /First item/);
  for (const message of recovery.failures) assert.match(message, /password|encrypted/i);
  assert.ok(recovery.cancelledRestored);
  assert.match(recovery.cancelledMessage, /incorrect/i);
  assert.equal(recovery.complete, 0);
  assert.equal(recovery.done, 0);
  for (const r of recovery.rendering) {
    assert.ok(r.locked);
    assert.match(r.message, new RegExp('injected final ' + r.op));
  }
  console.log('Final rendering failures and abandoned authentication retry', recovery);
  await page.locator('#pdf-password').fill('incorrect');
  await page
    .locator('#file')
    .setInputFiles({ name: 'protected.pdf', mimeType: 'application/pdf', buffer: encrypted });
  await page.waitForFunction(() => !document.querySelector('#pdf-retry').disabled);
  assert.ok(await page.locator('#search').isEnabled());
  assert.equal(await page.locator('#download').getAttribute('download'), 'resize.bdf');
  assert.ok(await page.locator('#download').isVisible());
  assert.ok(await page.locator('[data-export-run="pdf"]').isEnabled());
  await page.locator('#pdf-password').fill('demo');
  await page.locator('#pdf-retry').click();
  await page.waitForFunction(
    () =>
      document.querySelector('#download').download === 'protected.bdf' &&
      !document.querySelector('#download').hidden,
  );
  await page.evaluate(() => {
    window.failFinal = 'content';
  });
  await page.locator('#file').setInputFiles({
    name: 'final-failure.pdf',
    mimeType: 'application/pdf',
    buffer: fixture(false),
  });
  await page.waitForFunction(
    () =>
      document.querySelector('#status').textContent.includes('injected final content') &&
      !document.querySelector('#file').disabled,
  );
  assert.ok(await page.locator('#download').isHidden());
  assert.equal(await page.locator('#download').getAttribute('href'), null);
  assert.ok(await page.locator('[data-export-run="pdf"]').isDisabled());
  assert.ok(await page.locator('#search').isDisabled());
  console.log('Encrypted PDF retry passed');
} finally {
  await browser?.close();
  server.close();
}
