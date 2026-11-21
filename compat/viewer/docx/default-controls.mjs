import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFile } from 'node:fs/promises';

// All inputs use the normal unchecked file picker. A renamed spreadsheet is
// deliberately opened while the provisional Word canvas is still hidden.
export async function checkDefaultControls(page, word, sheet) {
  const picker = page.locator('#file');
  const choose = (name, buffer) =>
    picker.setInputFiles({ name, buffer, mimeType: 'application/octet-stream' });
  const complete = (name) =>
    page.waitForFunction(
      (name) =>
        !document.querySelector('#file').disabled &&
        document.querySelector('#download').download === name,
      name,
    );
  async function download() {
    let count = 0;
    const observed = () => count++;
    page.on('download', observed);
    try {
      const [file] = await Promise.all([
        page.waitForEvent('download'),
        page.locator('#download').evaluate((e) => e.click()),
      ]);
      const digest = createHash('sha256')
        .update(await readFile(await file.path()))
        .digest('hex');
      assert.equal(count, 1);
      return digest;
    } finally {
      page.off('download', observed);
    }
  }
  await page.evaluate(() => {
    events = [];
    calls = [];
    window.done = 0;
    window.callbacks = 0;
    window.adoptions = 0;
    document.querySelector('#preview').style.visibility = 'hidden';
  });
  await choose('abandoned.docx', word);
  await page.waitForFunction(
    () =>
      document.querySelector('#preview canvas[data-loaded="ready"]') &&
      events.some((e) => e.kind === 'index' && e.phase === 0),
  );
  assert.deepEqual(
    await page.evaluate(() => calls.filter((c) => c.type === 'page').map((c) => c.index)),
    [0],
  );
  await choose('spreadsheet.docx', sheet);
  await complete('spreadsheet.bdf');
  assert.deepEqual(
    await page.evaluate(() => [
      done,
      callbacks,
      adoptions,
      calls.some((c) => c.type === 'close'),
      calls.some((c) => c.type === 'finish'),
    ]),
    [0, 0, 1, true, false],
  );
  assert.equal(
    await download(),
    'ad9ebd75e0bf1267584cfe579f48e7a3c49bde5d8a5b550fd0932239a2ad83e0',
  );
  await page.evaluate(() => {
    document.querySelector('#preview').style.visibility = '';
    const renderer = testViewer.renderer,
      replace = renderer.replace;
    renderer.replace = (...args) => {
      renderer.replace = replace;
      throw Error('controlled final replacement failure');
    };
    window.done = 0;
    window.callbacks = 0;
    window.adoptions = 0;
  });
  await choose('failed.docx', word);
  await page.waitForFunction(() =>
    document.querySelector('#status').textContent.includes('controlled final replacement failure'),
  );
  assert.deepEqual(
    await page.evaluate(() => [
      done,
      callbacks,
      adoptions,
      document.querySelector('#download').hidden,
      Array.from(document.querySelector('#view').options, (o) => o.value),
    ]),
    [0, 0, 0, true, ['pages']],
  );
  await choose('word.pdf', word);
  await complete('word.bdf');
  assert.deepEqual(
    await page.evaluate(() => [
      done,
      callbacks,
      adoptions,
      testViewer.document.views.map((v) => v.id),
    ]),
    [1, 1, 1, ['pages', 'scroll']],
  );
  assert.equal(
    await download(),
    'ddaddc4aad692e76206c0c4cc872a34cf78bebcf90ba46bad9c29c8c20aa81c2',
  );
  const failedStream = await page.evaluate(
    async (bytes) => {
      const { bdf_create_native_converter } = await import('../browser.js');
      const siteWorker = window.lastNativeWorker;
      const c = bdf_create_native_converter('../native_converter_worker.js');
      try {
        await c.ready;
        const { stream, previewKind } = await c.open(Uint8Array.from(bytes), {
          progressivePreview: true,
          docxPreview: { view: 'both' },
          acceptedPreviewKinds: ['docxBoth'],
        });
        c.worker.postMessage({ finishFault: true });
        const [finish] = await Promise.allSettled([c.finish(stream)]);
        const [late] = await Promise.allSettled([c.page(stream, 0)]);
        return [previewKind, finish.status, finish.reason?.message, late.status];
      } finally {
        c.terminate();
        window.lastNativeWorker = siteWorker;
      }
    },
    [...word],
  );
  assert.deepEqual(failedStream, [
    'docxBoth',
    'rejected',
    'controlled scroll conversion failure',
    'rejected',
  ]);
  console.log(
    'PASS cancelled hidden default DOCX, legacy renamed XLSX, final replacement failure and renamed DOCX recovery',
  );
}
