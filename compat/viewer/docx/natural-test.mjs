import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { createHash } from 'node:crypto';
import { BdfDocument, BufferSource, decodeTextIndex } from '@bdfkit/core';
import { checkBasicInlineRasterDelta } from './inline-raster-batch-guard.mjs';

export async function checkNatural(page, both = false) {
  const data = await readFile(new URL(both ? 'prose-both.docx' : 'prose.docx', import.meta.url));
  await page.evaluate((both) => {
    window.naturalInput = true;
    window.firstReturned = false;
    window.events = [];
    window.done = 0;
    window.callbacks = 0;
    window.adoptions = 0;
    if (both) {
      testViewer.addEventListener(
        'conversionprogress',
        () => {
          testViewer.stage.scrollTop = 75;
          window.readingPosition = [testViewer.view.id, testViewer.stage.scrollTop];
        },
        { once: true },
      );
      const renderer = testViewer.renderer;
      const originals = [renderer.open, renderer.replace];
      const mutations = [];
      for (const [i, name] of ['open', 'replace'].entries()) {
        renderer[name] = function (...args) {
          mutations.push(name);
          return originals[i].apply(this, args);
        };
      }
      window.restoreRendererProbe = () => {
        [renderer.open, renderer.replace] = originals;
        return mutations;
      };
      const selector = document.querySelector('#view');
      let available = false;
      window.choiceObserver = new MutationObserver(() => {
        const next =
          !selector.disabled &&
          Array.from(selector.options).some((o) => o.value === 'scroll' && !o.disabled);
        if (next && !available) events.push({ kind: 'selectable', at: tick(), done });
        available = next;
      });
      window.choiceObserver.observe(selector, { childList: true, attributes: true, subtree: true });
    }
  }, both);
  await page.locator('#preview').scrollIntoViewIfNeeded();
  await page
    .locator('#file')
    .setInputFiles({ name: 'prose.docx', mimeType: 'application/octet-stream', buffer: data });
  const prompt = page.getByRole('button', { name: 'フォントなしで続ける' });
  await Promise.race([prompt.waitFor({ state: 'visible' }), page.waitForFunction(() => done > 0)]);
  if (await prompt.isVisible()) await prompt.click();
  await page.waitForFunction(
    () => done === 1 || document.querySelector('#status').classList.contains('error'),
  );
  const { events, done, callbacks } = await page.evaluate(() => ({ events, done, callbacks }));
  assert.deepEqual([done, callbacks], [1, 1]);
  let selectedScrollText;
  if (both) {
    assert.deepEqual(
      await page.evaluate(() => [testViewer.view.id, testViewer.stage.scrollTop]),
      await page.evaluate(() => readingPosition),
    );
    assert.ok((await page.evaluate(() => readingPosition))[1] > 0);
    const scroll = events.filter((e) => e.kind === 'scroll'),
      available = events.filter((e) => e.kind === 'selectable');
    assert.deepEqual(await page.evaluate(() => restoreRendererProbe()), ['open', 'replace']);
    assert.equal(scroll.length, 1);
    assert.equal(scroll[0].phase, 'finish');
    assert.ok(
      events.some((e) => e.kind === 'scroll-line') &&
        events
          .filter((e) => e.kind === 'scroll-line')
          .every((e) => e.phase === 'finish' && e.at >= scroll[0].at),
    );
    assert.equal(available.length, 1);
    assert.equal(available[0].done, 1);
    assert.ok(
      events.find((e) => e.kind === 'red').at < scroll[0].at && scroll[0].at < available[0].at,
    );
    assert.deepEqual(
      await page.evaluate(() => {
        choiceObserver.disconnect();
        return [
          adoptions,
          testViewer.view.id,
          ...Array.from(document.querySelector('#view').options, (o) => o.value),
        ];
      }),
      [1, 'pages', 'pages', 'scroll'],
    );
    await page.locator('#view').selectOption('scroll');
    await page.waitForFunction(
      () =>
        testViewer.view.id === 'scroll' &&
        document.querySelector('#preview canvas[data-loaded="ready"]'),
    );
    assert.equal(await page.evaluate(async () => (await testViewer.find('section0001')).total), 1);
    await page.waitForFunction(() =>
      Array.from(document.querySelectorAll('#preview .bdfTextLayer')).some((layer) =>
        layer.textContent.includes('section0001'),
      ),
    );
    const copied = await page.evaluate(async () => {
      const layer = Array.from(document.querySelectorAll('#preview .bdfTextLayer')).find((l) =>
        l.textContent.includes('section0001'),
      );
      const range = document.createRange();
      range.selectNodeContents(layer);
      const selection = getSelection();
      selection.removeAllRanges();
      selection.addRange(range);
      const text = (await import('../browser.js')).bdf_selection_text(testViewer.host);
      selection.removeAllRanges();
      return text;
    });
    assert.ok(copied.includes('section0001'));
    selectedScrollText = copied;
    console.log(
      'PASS default visible ink/scroll generation/Scroll selectable',
      events.find((e) => e.kind === 'red').at,
      scroll[0].at,
      available[0].at,
    );
  }
  const first = events.find((e) => e.kind === 'red');
  const later = (k) => events.find((e) => e.phase === 1 && e.kind === k);
  const continuation = later('source');
  assert.ok(continuation && continuation.value[1] > 0);
  assert.ok(
    events.some(
      (e) => e.phase === 0 && e.kind === 'source' && e.value[0] === continuation.value[0],
    ),
  );
  assert.ok(
    !events.some(
      (e) => e.phase === 'open' && ['glyph', 'source', 'mark', 'part', 'index'].includes(e.kind),
    ),
  );
  assert.ok(
    events
      .filter((e) => e.phase === 0 && e.kind === 'source' && e.value[0] === continuation.value[0])
      .every((e) => e.value[2] <= continuation.value[1]),
  );
  const positions = events.filter((e) => e.kind === 'placed' && e.phase === 0);
  assert.ok(
    positions.length > 0 &&
      positions.every(
        (e) =>
          e.value &&
          (e.value[0] < continuation.value[0] ||
            (e.value[0] === continuation.value[0] && e.value[1] < continuation.value[1])),
      ),
  );
  assert.deepEqual(later('placed').value, continuation.value.slice(0, 2));
  const sequence = [
    first,
    continuation,
    ...['placed', 'glyph', 'mark', 'part', 'index'].map(later),
  ].map((e) => e.at);
  assert.ok(
    sequence.every((n, i) => i === 0 || sequence[i - 1] < n),
    JSON.stringify(sequence),
  );
  await page.evaluate(() => {
    window.naturalInput = false;
  });
  const evidence = await page.evaluate(
    async ({ bytes, both, selectedScrollText }) => {
      const {
        bdf_create_native_converter,
        bdf_create_render_worker,
        bdf_create_viewer,
        bdf_selection_text,
      } = await import('../browser.js');
      const siteWorker = window.lastNativeWorker;
      const options = {
        name: 'prose.docx',
        docxPreview: { view: both ? 'both' : 'pages' },
        progressivePreview: true,
        acceptedPreviewKinds: [both ? 'docxBoth' : 'docxPages'],
      };
      const w = bdf_create_native_converter('../plain-candidate.js');
      const oracle = bdf_create_native_converter(
        both ? '../both-oracle.js' : '../natural-oracle.js',
      );
      const renderer = bdf_create_render_worker('../render_worker.js');
      const data = Uint8Array.from(bytes),
        digest = async (bytes) =>
          Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256', bytes))).join('.');
      const pixels = async (bytes, index) => {
        await renderer.open({ kind: 'buffer', buffer: bytes.slice().buffer });
        const bitmap = await renderer.page('pages', index, 1);
        const canvas = document.createElement('canvas');
        canvas.width = bitmap.width;
        canvas.height = bitmap.height;
        const ctx = canvas.getContext('2d');
        ctx.drawImage(bitmap, 0, 0);
        bitmap.close();
        return digest(ctx.getImageData(0, 0, canvas.width, canvas.height).data);
      };
      const host = document.createElement('section');
      host.style.cssText = 'position:fixed;inset:0;background:white';
      document.body.append(host);
      const viewer = bdf_create_viewer(host, {
        workerUrl: new URL('../render_worker.js', location.href).href,
        layout: 'single',
      });
      async function copyPage(bytes, index, viewId = 'pages') {
        await viewer.open({ kind: 'buffer', buffer: bytes.slice().buffer });
        if (viewer.view.id !== viewId) viewer.setView(viewId);
        viewer.scrollToPage(index);
        const sel = '[data-bdf-page="' + index + '"] .bdfTextLayer';
        const deadline = performance.now() + 10000;
        while (!host.querySelector(sel)?.textContent) {
          if (performance.now() > deadline) throw Error('text layer unavailable ' + index);
          await new Promise(requestAnimationFrame);
        }
        const range = document.createRange();
        range.selectNodeContents(host.querySelector(sel));
        const selection = getSelection();
        selection.removeAllRanges();
        selection.addRange(range);
        const text = bdf_selection_text(host);
        selection.removeAllRanges();
        const token = text.match(/section[0-9]{4}|An intense quotation/)?.[0];
        const matches = token ? (await viewer.find(token)).total : 0;
        if (!token || matches !== 1)
          throw Error(
            'search failed ' +
              JSON.stringify({
                index,
                token,
                matches,
                view: viewer.view.id,
                text: text.slice(0, 150),
              }),
          );
        return text;
      }
      try {
        await Promise.all([w.ready, oracle.ready]);
        const baseline = await oracle.convert(data, {
          name: options.name,
          params: both ? {} : { views: 'pages' },
        });
        if (both) {
          if (baseline.summary !== '5 page(s), 3 scroll strip(s), 0 embedded font(s)')
            throw Error(baseline.summary);
          if ((await copyPage(baseline.bdf, 0, 'scroll')) !== selectedScrollText)
            throw Error('Scroll selection mismatch');
        }
        const outputs = [];
        for (const mode of ['immediate', 'partial', 'reverse']) {
          const opened = await w.open(data, options);
          if (opened.previewKind !== (both ? 'docxBoth' : 'docxPages') || opened.pages < 2)
            throw Error('expected natural pages');
          if (mode === 'partial') await w.page(opened.stream, 0);
          if (mode === 'reverse') {
            for (let i = opened.pages - 1; i >= 0; i--) {
              const a = await w.page(opened.stream, i);
              if ((await pixels(a.bdf, 0)) !== (await pixels(baseline.bdf, i)))
                throw Error('pixel mismatch on ' + i);
              if ((await copyPage(a.bdf, 0)) !== (await copyPage(baseline.bdf, i)))
                throw Error('selection mismatch on ' + i);
              outputs[i] = [...a.bdf];
            }
            if (
              (await digest((await w.page(opened.stream, 0)).bdf)) !==
              (await digest(Uint8Array.from(outputs[0])))
            )
              throw Error('repeat mismatch');
          }
          const final = await w.finish(opened.stream);
          if (
            (await digest(final.bdf)) !== (await digest(baseline.bdf)) ||
            final.summary !== baseline.summary ||
            JSON.stringify(final.warnings) !== JSON.stringify(baseline.warnings)
          )
            throw Error(
              'finish mismatch ' +
                JSON.stringify([
                  mode,
                  final.bdf.length,
                  baseline.bdf.length,
                  final.summary,
                  baseline.summary,
                  final.warnings,
                  baseline.warnings,
                ]),
            );
          await w.close(opened.stream);
        }
        for (const params of [{}, { views: 'scroll' }, { views: 'both' }]) {
          const opts = { name: 'prose.docx', params };
          const a = await w.convert(data, opts),
            b = await oracle.convert(data, opts);
          if (
            (await digest(a.bdf)) !== (await digest(b.bdf)) ||
            a.summary !== b.summary ||
            JSON.stringify(a.warnings) !== JSON.stringify(b.warnings)
          )
            throw Error('default/scroll mismatch');
        }
        const basic = new Uint8Array(await (await fetch('../samples/basic.docx')).arrayBuffer());
        const font = new Uint8Array(await (await fetch('../samples/stix.ttf')).arrayBuffer());
        const pages = '2,2,9999';
        const selected = await oracle.convert(data, {
          name: options.name,
          params: {views: both ? 'both' : 'pages'},
          pages,
        });
        for (const readPage of [false, true]) {
          const opened = await w.open(data, {...options, pages});
          if (opened.previewKind !== (both ? 'docxBoth' : 'docxPages') || opened.pages !== 1)
            throw Error('expected one selected preview page');
          if (readPage) {
            const page = await w.page(opened.stream, 0);
            if ((await pixels(page.bdf, 0)) !== (await pixels(selected.bdf, 0)))
              throw Error('selected preview pixels differ from batch');
            if ((await copyPage(page.bdf, 0)) !== (await copyPage(selected.bdf, 0)))
              throw Error('selected preview text differs from batch');
          }
          const final = await w.finish(opened.stream);
          if (
            (await digest(final.bdf)) !== (await digest(selected.bdf)) ||
            final.summary !== selected.summary ||
            JSON.stringify(final.warnings) !== JSON.stringify(selected.warnings)
          ) throw Error('selected finish differs from batch');
        }
        let basicFallback;
        for (const [input, opts] of [
          [basic, options],
          [data, { name: options.name }],
          [data, { ...options, acceptedPreviewKinds: [], pages }],
          [data, { ...options, params: { views: 'scroll' } }],
          [data, { ...options, fontFiles: [{ name: 'stix.ttf', bytes: font }] }],
          [data, { ...options, pages: '9999' }],
        ]) {
          const a = await w.open(input, opts),
            b = await oracle.open(input, opts);
          if (
            a.provisional || b.provisional ||
            a.pages !== b.pages ||
            a.summary !== b.summary ||
            JSON.stringify(a.warnings) !== JSON.stringify(b.warnings)
          )
            throw Error('batch fallback contract differs from baseline');
          if (input === basic) {
            const current = await w.convert(basic, {
              name: opts.name, params: {views: both ? 'both' : 'pages'},
            });
            if ((await digest(a.bdf)) !== (await digest(current.bdf)) ||
                a.summary !== current.summary ||
                JSON.stringify(a.warnings) !== JSON.stringify(current.warnings))
              throw Error('basic fallback differs from same-worker batch');
            basicFallback = {before: [...b.bdf], after: [...a.bdf]};
          } else if ((await digest(a.bdf)) !== (await digest(b.bdf))) {
            throw Error('batch fallback differs from baseline');
          }
          if (a.stream != null) await w.close(a.stream);
          if (b.stream != null) await oracle.close(b.stream);
        }
        return { full: [...baseline.bdf], outputs, summary: baseline.summary, basicFallback };
      } finally {
        viewer.destroy();
        host.remove();
        w.terminate();
        oracle.terminate();
        renderer.terminate();
        window.lastNativeWorker = siteWorker;
      }
    },
    { bytes: [...data], both, selectedScrollText },
  );
  assert.ok(evidence.basicFallback, 'basic fallback must be exercised');
  await checkBasicInlineRasterDelta(
    Uint8Array.from(evidence.basicFallback.before), Uint8Array.from(evidence.basicFallback.after),
  );
  const index = async (bytes) => {
    const doc = await BdfDocument.open(new BufferSource(Uint8Array.from(bytes)));
    return decodeTextIndex(await doc.part(doc.manifest.views[0].textIndex));
  };
  const full = await index(evidence.full);
  for (const [i, bytes] of evidence.outputs.entries()) {
    assert.deepEqual(
      await index(bytes),
      full.filter((r) => r.a === i).map((r) => ({ ...r, a: 0 })),
    );
  }
  let saves = 0;
  const onSave = () => saves++;
  page.on('download', onSave);
  const [saved] = await Promise.all([
    page.waitForEvent('download'),
    page.locator('#download').evaluate((e) => e.click()),
  ]);
  assert.deepEqual(await readFile(await saved.path()), Buffer.from(evidence.full));
  page.off('download', onSave);
  assert.equal(saves, 1);
  console.log(
    'PASS natural paragraphs: canvas/source/placement/glyph/MARK/part/IDX',
    sequence,
    'continuation',
    continuation.value,
    'pages',
    evidence.outputs.length,
    evidence.summary,
    'final bytes',
    evidence.full.length,
    'SHA256',
    createHash('sha256').update(Buffer.from(evidence.full)).digest('hex'),
  );
}
