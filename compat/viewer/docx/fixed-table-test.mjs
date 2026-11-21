// Observe the real layout and row emission, not the request queue.
import assert from 'node:assert/strict';
import {spawnSync} from 'node:child_process';
import {createHash} from 'node:crypto';
import {mkdtemp, readFile, writeFile} from 'node:fs/promises';
import {createServer} from 'node:http';
import {tmpdir} from 'node:os';
import {join, resolve} from 'node:path';
import {fileURLToPath} from 'node:url';
import {BdfDocument, BufferSource} from '@bdfkit/core';
import {chromium} from 'playwright';

const [candidate, baseline, pages, evidence] = process.argv.slice(2);
assert.ok(candidate && baseline && pages && evidence, 'usage: fixed-table-test.mjs WORKER BASELINE_WORKER PAGES_DIR EVIDENCE_DIR');
const fixtureDir = await mkdtemp(join(tmpdir(), 'bdf-fixed-table-fixtures.'));
const created = spawnSync('python3', [
  fileURLToPath(new URL('fixed-table-fixtures.py', import.meta.url)), fixtureDir,
], {encoding: 'utf8'});
assert.equal(created.status, 0, created.stderr);
const names = ['fixed', 'no-table', 'overflow', 'auto-height', 'first-page', 'uncertain-width', 'missing-cantsplit', 'non-ascii-cell', 'cell-wrap'];
const inputs = Object.fromEntries(await Promise.all(names.map(async name => [name, [...await readFile(join(fixtureDir, name + '.docx'))]])));

let code = await readFile(candidate, 'utf8');
for (const [suffix, event] of [
  ['docx__flow__emit__table', 'table-flow-entry'],
  ['docx__layout__table', 'table-cell-layout'],
  ['docx__emit__table__row', 'table-row-draw-entry'],
]) {
  const signature = new RegExp('function \\w+' + suffix + '\\([^\\n]*?\\) \\{', 'g');
  assert.equal([...code.matchAll(signature)].length, 1, 'probe anchoring: ' + suffix);
  code = code.replace(signature, '$& __fixedTableTrace(' + JSON.stringify(event) + ');');
}
code = `
let __fixedTableCounter; let __fixedTablePhase;
function __fixedTableTrace(kind) {
  if (__fixedTableCounter) postMessage({fixedTableTrace:{
    kind, phase: __fixedTablePhase, at: Atomics.add(__fixedTableCounter,0,1)
  }});
}
addEventListener('message', ({data}) => {
  if (data?.fixedTableCounter) {
    __fixedTableCounter = data.fixedTableCounter;
    return;
  }
  if (data?.type) __fixedTablePhase = data.type === 'page' ? 'page:' + data.index : data.type;
}, true);
` + code;

const assets = new Map([
  ['/browser.js', await readFile(resolve(pages, 'browser.js'))],
  ['/render_worker.js', await readFile(resolve(pages, 'render_worker.js'))],
  ['/candidate-worker.js', code],
  ['/plain-candidate-worker.js', await readFile(candidate)],
  ['/baseline-worker.js', await readFile(baseline)],
]);
const server = createServer((req, res) => {
  const data = assets.get(req.url);
  const headers = {
    'Content-Type': req.url === '/' ? 'text/html' : 'text/javascript',
    'Cross-Origin-Embedder-Policy': 'require-corp',
    'Cross-Origin-Opener-Policy': 'same-origin',
  };
  if (req.url === '/') return res.writeHead(200, headers).end('<!doctype html><title>Fixed table preview</title>');
  if (data) return res.writeHead(200, headers).end(data);
  res.writeHead(404).end();
});
await new Promise((ok, fail) => { server.once('error', fail); server.listen(0, '127.0.0.1', ok); });
let browser;
try {
  browser = await chromium.launch();
  const page = await browser.newPage({viewport: {width: 1120, height: 990}, deviceScaleFactor: 1});
  const errors = [];
  page.on('pageerror', error => errors.push(error.message));
  await page.goto(`http://127.0.0.1:${server.address().port}/`);
  const result = await page.evaluate(async cases => {
    const {bdf_create_native_converter, bdf_create_viewer} = await import('/browser.js');
    const counter = new Int32Array(new SharedArrayBuffer(4));
    const transport = [];
    const trace = [];
    const WorkerClass = Worker;
    window.Worker = class extends WorkerClass {
      constructor(url, ...options) {
        super(url, ...options);
        this.tracingTable = String(url).endsWith('/candidate-worker.js');
        if (this.tracingTable) {
          this.addEventListener('message', ({data}) => {
            if (data?.fixedTableTrace) trace.push(data.fixedTableTrace);
            if (data?.result?.format === 'docx' && this.openIds?.has(data.id)) {
              transport.push({kind: data.result.previewKind, provisional: data.result.provisional, pages: data.result.pages});
            }
          });
          super.postMessage({fixedTableCounter: counter});
        }
      }
      postMessage(data, ...rest) {
        if (this.tracingTable && data?.type === 'open') (this.openIds ??= new Set()).add(data.id);
        return super.postMessage(data, ...rest);
      }
    };
    const host = document.createElement('section');
    host.style.cssText = 'position:fixed;inset:0;background:white';
    document.body.append(host);
    const viewer = bdf_create_viewer(host, {workerUrl: '/render_worker.js', layout: 'single'});
    const worker = bdf_create_native_converter(location.origin + '/candidate-worker.js');
    const plain = bdf_create_native_converter(location.origin + '/plain-candidate-worker.js');
    const old = bdf_create_native_converter(location.origin + '/baseline-worker.js');
    await Promise.all([worker.ready, plain.ready, old.ready]);
    const options = {name: 'fixed.docx', progressivePreview: true, docxPreview: {view: 'both'}};
    const wire = {...options, acceptedPreviewKinds: ['docxBoth']};
    const fixed = Uint8Array.from(cases.fixed);
    const bytes = value => new Uint8Array(value?.bdf ?? value);
    const equal = (a, b) => {
      const x = bytes(a), y = bytes(b);
      return x.length === y.length && x.every((v, i) => v === y[i]);
    };
    const firstInk = new Map();
    const original = CanvasRenderingContext2D.prototype.drawImage;
    CanvasRenderingContext2D.prototype.drawImage = function (...args) {
      const value = original.apply(this, args), c = this.canvas;
      const frame = c.closest('div[data-bdf-page]');
      const i = Number(frame?.dataset.bdfPage);
      if (!frame || !host.contains(c) || !c.width || !c.height || firstInk.has(i)) return value;
      const rect = c.getBoundingClientRect(), d = this.getImageData(0, 0, c.width, c.height).data;
      // The lead line ends before y=52. In the allowed table fixture darkness
      // there can only come from its cell, not from page 2's leading paragraph.
      const lower = i === 1 ? Math.floor(c.height * 52 / 432) : 0;
      for (let y = lower; y < c.height; y++) for (let x = 0; x < c.width; x++) {
        const offset = (y * c.width + x) * 4;
        if (d[offset] >= 110 || d[offset+1] >= 110 || d[offset+2] >= 110 || d[offset+3] !== 255) continue;
        const px = rect.left + (x+0.5)*rect.width/c.width, py = rect.top + (y+0.5)*rect.height/c.height;
        const visible = document.elementsFromPoint(px, py).includes(c);
        if (i === 0 && !visible) continue;
        firstInk.set(i, {at: Atomics.add(counter,0,1), visible, x, y});
        return value;
      }
      return value;
    };
    try {
      let complete, failed;
      const done = new Promise((yes, no) => { complete = yes; failed = no; });
      const opened = viewer.openFile(worker, fixed, {
        ...options, onPreviewComplete: complete, onPreviewFailure: failed,
      });
      await opened;
      let watchdog;
      const final = await Promise.race([done, new Promise((_, no) => {
        watchdog = setTimeout(() => no(Error('viewer completion timed out: ' +
          JSON.stringify({transport, trace, firstInk: [...firstInk]}))), 12000);
      })]).finally(() => clearTimeout(watchdog));
      const legacy = await old.convert(fixed, {name: options.name});
      if (!equal(final, legacy) || JSON.stringify(final.warnings) !== JSON.stringify(legacy.warnings)) {
        throw Error('viewer final result differs from pinned batch');
      }
      viewer.scrollToPage(1);
      await new Promise((yes, no) => {
        const end = performance.now() + 8000;
        const check = () => {
          if (firstInk.has(1)) yes();
          else if (performance.now() >= end) no(Error('no table ink in page 2 canvas'));
          else requestAnimationFrame(check);
        };
        check();
      });
      const find = await viewer.find('FixedCellInk');
      if (find.total !== 1 || find.index !== 0) throw Error('Viewer search mismatch ' + JSON.stringify(find));
      const direct = await plain.open(fixed, wire);
      const directEarly = await plain.finish(direct.stream);
      const reversed = await plain.open(fixed, wire);
      const rawPage2 = await plain.page(reversed.stream, 1);
      await plain.page(reversed.stream, 0);
      const repeated = await plain.page(reversed.stream, 1);
      const end = await plain.finish(reversed.stream);
      await plain.close(direct.stream);
      await plain.close(reversed.stream);
      if (!direct.provisional || !reversed.provisional || !equal(directEarly, legacy) ||
          !equal(rawPage2, repeated) || !equal(end, legacy) ||
          JSON.stringify(end.warnings) !== JSON.stringify(legacy.warnings)) {
        throw Error('early/reversed/duplicate preview compatibility');
      }
      const tests = [];
      const check = async (name, input, candidateOptions, expected) => {
        const a = await plain.open(input, candidateOptions);
        const b = await old.open(input, candidateOptions);
        const good = a.provisional === true;
        const finalA = good ? await plain.finish(a.stream) : a;
        const finalB = b.provisional ? await old.finish(b.stream) : b;
        if (a.stream !== undefined) await plain.close(a.stream);
        if (b.stream !== undefined) await old.close(b.stream);
        if (good !== expected || !equal(finalA, finalB) || JSON.stringify(finalA.warnings) !== JSON.stringify(finalB.warnings)) {
          throw Error('legacy/eligibility control failed: ' + name);
        }
        tests.push({name, provisional: good});
      };
      for (const name of Object.keys(cases).filter(k => k !== 'fixed')) {
        await check(name, Uint8Array.from(cases[name]), {...wire, name: name + '.docx'}, name === 'no-table');
      }
      for (const view of ['pages', 'scroll']) {
        await check(view, fixed, {...wire, docxPreview: {view}, acceptedPreviewKinds: ['docxPages', 'docxBoth']}, false);
      }
      await check('selected', fixed, {...wire, pages: '2'}, false);
      await check('old-client', fixed, {...wire, acceptedPreviewKinds: []}, false);
      return {trace, transport, firstInk: [...firstInk], tests, find, final: [...bytes(final)], page2: [...bytes(rawPage2)]};
    } finally {
      CanvasRenderingContext2D.prototype.drawImage = original;
      viewer.destroy();
      worker.terminate();
      plain.terminate();
      old.terminate();
    }
  }, inputs);
  assert.deepEqual(errors, []);
  assert.deepEqual(result.transport, [{kind: 'docxBoth', provisional: true, pages: 2}]);
  assert.equal(result.trace.some(e => e.phase === 'open' || e.phase === 'page:0'), false, 'no eager table layout/render');
  const flow = result.trace.find(e => e.phase === 'page:1' && e.kind === 'table-flow-entry');
  const laid = result.trace.find(e => e.phase === 'page:1' && e.kind === 'table-cell-layout');
  const rendered = result.trace.find(e => e.phase === 'page:1' && e.kind === 'table-row-draw-entry');
  const ink = new Map(result.firstInk);
  assert.equal(ink.get(0)?.visible, true, 'page 1 ink is genuinely visible');
  assert.ok(flow && laid && rendered && ink.get(0).at < flow.at && flow.at < laid.at && laid.at < rendered.at && ink.get(1).at > rendered.at,
    JSON.stringify({trace:result.trace, ink:result.firstInk}));
  const final = Uint8Array.from(result.final);
  const doc = await BdfDocument.open(new BufferSource(final));
  const second = await BdfDocument.open(new BufferSource(Uint8Array.from(result.page2)));
  assert.deepEqual(doc.manifest.views.map(v => [v.id, v.pages.length]), [['pages', 2], ['scroll', 1]]);
  const entries = [];
  for (const view of doc.manifest.views) entries.push((await doc.textIndex(view)).filter(x => x.text === 'FixedCellInk').map(x => x.a));
  assert.deepEqual(entries, [[1], [0]]);
  assert.ok((await second.textIndex(second.manifest.views[0])).some(x => x.a === 0 && x.text === 'FixedCellInk'));
  const {trace, transport, firstInk, tests, find} = result;
  const report = {trace, transport, firstInk, tests, find, entries, bytes: final.length,
    sha256: createHash('sha256').update(final).digest('hex'), fixtureDir, errors};
  console.log(JSON.stringify(report, null, 2));
  await writeFile(join(evidence, 'fixed-table-browser.json'), JSON.stringify(report, null, 2) + '\n', {flag: 'wx'});
} finally {
  await browser?.close();
  await new Promise(ok => server.close(ok));
}
