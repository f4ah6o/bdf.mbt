import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { createHash } from 'node:crypto';
import { BdfDocument, BufferSource, decodeTextIndex } from '@bdfkit/core';

export async function checkNatural(page) {
  const data = await readFile(new URL('prose.docx', import.meta.url));
  await page.evaluate(() => {
    window.naturalInput = true;
    window.firstReturned = false;
    window.events = [];
    window.done = 0;
    window.callbacks = 0;
  });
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
    async (bytes) => {
      const {
        bdf_create_native_converter,
        bdf_create_render_worker,
        bdf_create_viewer,
        bdf_selection_text,
      } = await import('../browser.js');
      const siteWorker = window.lastNativeWorker;
      const options = {
        name: 'prose.docx',
        docxPreview: { view: 'pages' },
        progressivePreview: true,
        acceptedPreviewKinds: ['docxPages'],
      };
      const w = bdf_create_native_converter('../native_converter_worker.js');
      const oracle = bdf_create_native_converter('../natural-oracle.js');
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
      async function copyPage(bytes, index) {
        await viewer.open({ kind: 'buffer', buffer: bytes.slice().buffer });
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
        const token = text.match(/section[0-9]{4}/)?.[0];
        if (!token || (await viewer.find(token)).total !== 1)
          throw Error('search failed on ' + index);
        return text;
      }
      try {
        await Promise.all([w.ready, oracle.ready]);
        const baseline = await oracle.convert(data, {
          name: options.name,
          params: { views: 'pages' },
        });
        const outputs = [];
        for (const mode of ['immediate', 'partial', 'reverse']) {
          const opened = await w.open(data, options);
          if (opened.previewKind !== 'docxPages' || opened.pages < 2)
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
        for (const [input, opts] of [
          [basic, options],
          [data, { ...options, pages: '2' }],
        ]) {
          const a = await w.open(input, opts),
            b = await oracle.open(input, opts);
          if (
            a.provisional ||
            a.pages !== b.pages ||
            (await digest(a.bdf)) !== (await digest(b.bdf)) ||
            a.summary !== b.summary ||
            JSON.stringify(a.warnings) !== JSON.stringify(b.warnings)
          )
            throw Error('complex/selected fallback mismatch');
          if (a.stream != null) await w.close(a.stream);
          if (b.stream != null) await oracle.close(b.stream);
        }
        return { full: [...baseline.bdf], outputs };
      } finally {
        viewer.destroy();
        host.remove();
        w.terminate();
        oracle.terminate();
        renderer.terminate();
        window.lastNativeWorker = siteWorker;
      }
    },
    [...data],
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
  const [saved] = await Promise.all([
    page.waitForEvent('download'),
    page.locator('#download').evaluate((e) => e.click()),
  ]);
  assert.deepEqual(await readFile(await saved.path()), Buffer.from(evidence.full));
  console.log(
    'PASS natural paragraphs: canvas/source/placement/glyph/MARK/part/IDX',
    sequence,
    'continuation',
    continuation.value,
    'pages',
    evidence.outputs.length,
    'final bytes',
    evidence.full.length,
    'SHA256',
    createHash('sha256').update(Buffer.from(evidence.full)).digest('hex'),
  );
}
