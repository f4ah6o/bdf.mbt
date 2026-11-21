import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { execFileSync } from 'node:child_process';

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
  await page.locator('[data-export-run="md"]').evaluate(b => b.click());
  await page.waitForFunction(() => document.querySelector('[data-export-md-save]').hasAttribute('href'));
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
  assert.deepEqual(await page.evaluate(() => [
    document.querySelector('[data-export-markdown]').value,
    document.querySelector('[data-export-md-save]').hasAttribute('href'),
  ]), ['', false]);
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

function checkBasicMarkdownArchive(path, expectedMarkdown) {
  // Use the standard ZIP reader so a plaintext fallback or corrupt archive cannot pass.
  const archive = JSON.parse(execFileSync('python3', ['-c', `
import hashlib, json, sys, zipfile
with zipfile.ZipFile(sys.argv[1]) as archive:
    names = archive.namelist()
    image = archive.read('images/a420f9e0940ff991.png')
    print(json.dumps([names, archive.read('basic.md').decode('utf-8'), hashlib.sha256(image).hexdigest()]))
`, path], { encoding: 'utf8' }));
  assert.deepEqual(archive[0], ['basic.md', 'images/a420f9e0940ff991.png']);
  assert.equal(archive[1], expectedMarkdown);
  // Hash of the inline PNG from the independently pinned historical export.
  assert.equal(archive[2], 'a420f9e0940ff9912db2b7fe428f5b461de0a821470bbbaf71f7760e9b3bcc0c');
}

// Run the same unchecked file-picker and export operations on #255 and the candidate.
export async function checkBatchExports(page, files, candidate, historical) {
  const counts = () => page.evaluate(() => [done, callbacks, adoptions, [...changes]]);
  const reset = () => page.evaluate(() => {
    window.done = window.callbacks = window.adoptions = 0;
    window.changes = [];
  });
  const choose = (name, buffer) => page.locator('#file').setInputFiles({
    name, buffer, mimeType: 'application/octet-stream',
  });
  const complete = name => page.waitForFunction(name =>
    !document.querySelector('#file').disabled && document.querySelector('#download').download === name, name);
  async function save(selector, expectedMarkdown, capture) {
    const [file] = await Promise.all([page.waitForEvent('download'), page.locator(selector).evaluate(a => a.click())]);
    const filename = file.suggestedFilename(), path = await file.path();
    if (expectedMarkdown !== undefined) {
      assert.equal(filename, 'basic.zip');
      checkBasicMarkdownArchive(path, expectedMarkdown);
    }
    const bytes = await readFile(path);
    if (capture) capture(bytes);
    return [filename, createHash('sha256').update(bytes).digest('hex')];
  }
  const markdown = () => page.evaluate(() => ({
    text: document.querySelector('[data-export-markdown]').value,
    href: document.querySelector('[data-export-md-save]').href,
    bdf: document.querySelector('#download').href,
  }));
  await page.evaluate(() => document.addEventListener('bdf:document', e => changes.push(e.detail?.name ?? null)));
  const results = [];
  let basic;
  for (const [i, name] of ['table', 'basic'].entries()) {
    await reset();
    await choose(name + '.docx', files[name]);
    if (i === 0) await page.getByRole('button', {name: 'フォントなしで続ける'}).click();
    await complete(name + '.bdf');
    assert.deepEqual(await counts(), [0, 0, 1, [name + '.docx']]);
    results.push(await save('#download', undefined, name === 'basic' ? bytes => { basic = bytes; } : undefined));
  }
  await page.locator('[data-export-run="md"]').evaluate(b => b.click());
  await page.waitForFunction(() => document.querySelector('[data-export-md-save]').hasAttribute('href'));
  const before = await markdown();
  if (historical) assert.equal(before.text.length, 3576);
  else assert.match(before.text, /BDF Word Converter[\s\S]*x<sup>2<\/sup>[\s\S]*H<sub>2<\/sub>O/);
  const md = await save('[data-export-md-save]', before.text);
  await reset();
  await choose('invalid.docx', files.invalid);
  await page.waitForFunction(() => !document.querySelector('#file').disabled && document.querySelector('#status').classList.contains('error'));
  assert.deepEqual(await counts(), [0, 0, 0, []]);
  assert.deepEqual(await markdown(), before);
  assert.deepEqual(await save('[data-export-md-save]'), md);
  assert.deepEqual(await save('#download'), results[1]);
  async function dropDuringWorkerError(firstName, firstBytes, nextName, nextBytes) {
    await reset();
    await page.evaluate(() => { window.holdNextError = true; });
    await choose(firstName, firstBytes);
    await page.waitForFunction(() => typeof window.releaseHeldError === 'function');
    const held = await page.evaluate(() => [
      document.querySelector('#file').disabled, document.querySelector('#status').classList.contains('error'),
      document.querySelector('#status').textContent, done, callbacks,
    ]);
    assert.deepEqual(held, [true, false, firstName + ' を開いています…', 0, 0]);
    await page.evaluate(({nextName, bytes}) => {
      const transfer = new DataTransfer();
      transfer.items.add(new File([Uint8Array.from(bytes)], nextName));
      document.dispatchEvent(new DragEvent('drop', {dataTransfer: transfer, bubbles: true}));
      releaseHeldError();
    }, {nextName, bytes: [...nextBytes]});
  }

  await dropDuringWorkerError('protected.pdf', files.encrypted, 'next-invalid.docx', files.invalid);
  await page.waitForFunction(() => !document.querySelector('#file').disabled &&
    document.querySelector('#status').classList.contains('error') &&
    document.querySelector('#status').textContent.includes('next-invalid.docx'));
  assert.equal(await page.locator('#document-name').textContent(), 'basic.docx');
  assert.equal(await page.locator('[data-export-run="md"]').isEnabled(), true);
  assert.deepEqual(await save('#download'), results[1]);
  if (candidate) {
    assert.deepEqual(await counts(), [0, 0, 0, []]);
    assert.deepEqual(await markdown(), before);
    assert.deepEqual(await save('[data-export-md-save]'), md);
  }
  await dropDuringWorkerError('delayed.docx', files.invalid, 'latest.docx', files.table);
  await complete('latest.bdf');
  assert.deepEqual(await counts(), [0, 0, 1, ['latest.docx']]);
  assert.equal((await save('#download'))[1], results[0][1]);
  console.log('PASS held PDF and Word errors before client delivery; busy with zero completions before drop; retained basic.bdf and adopted only latest.docx');
  console.log('PASS unchecked table and basic batch notifications 0/0, adoption 1; invalid DOCX retained', before.text.length, 'Markdown characters and both downloads', results, md);
  return { values: [...results, md, before.text], basic };
}
