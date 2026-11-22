import assert from 'node:assert/strict';
import { assertBasicTableMarkStrings, withoutBasicTableMarks } from './basic-table-marks.mjs';
import { BdfDocument, BufferSource, NoopSink, TextSearch, walk } from '@bdfkit/core';

function commands(object) {
  const sink = new NoopSink();
  const result = [];
  for (const method of Object.getOwnPropertyNames(NoopSink.prototype)) {
    if (method !== 'constructor') sink[method] = (...args) => result.push([method, ...args]);
  }
  walk(object, sink);
  return result;
}

function body(view) {
  const layers = view.pages[0].layers.filter(layer => layer.role === 'body');
  assert.equal(layers.length, 1);
  return layers[0].obj;
}

const imageText = ['An inline picture ', ' sits on the baseline.'];
const imageHash = 'a420f9e0940ff9912db2b7fe428f5b46';

export async function checkBasicInlineRasterDelta(oldBytes, newBytes) {
  const [old, current] = await Promise.all(
    [oldBytes, newBytes].map(bytes => BdfDocument.open(new BufferSource(bytes))),
  );
  const oldBody = body(old.view('pages'));
  const currentBody = body(current.view('pages'));
  assert.notEqual(currentBody, oldBody, 'the first physical body should change');

  // Ignore only the physical first body identity and archive offsets. All
  // other view/layer geometry, indexes, metadata and part hashes stay pinned.
  const normalized = (doc, changedBody) => {
    const manifest = structuredClone(doc.manifest);
    const first = manifest.views.find(view => view.id === 'pages').pages[0];
    first.layers.find(layer => layer.role === 'body').obj = '<basic-first-body>';
    manifest.parts = manifest.parts.filter(part => part.h !== changedBody)
      .map(({off, ...part}) => part).sort((a,b) => a.h.localeCompare(b.h));
    return manifest;
  };
  assert.deepEqual(normalized(current, currentBody), normalized(old, oldBody));
  for (const {id: view} of old.manifest.views) {
    const [before, after] = await Promise.all([
      old.textIndex(old.view(view)), current.textIndex(current.view(view)),
    ]);
    assert.deepEqual(after, before);
    const hits = new TextSearch(after).search('An inline picture');
    assert.ok(hits.length > 0);
    assert.deepEqual(hits, new TextSearch(before).search('An inline picture'));
  }

  const [{ops: oldOps, ...oldResources}, {ops: currentOps, ...currentResources}] =
    await Promise.all([old.object(oldBody), current.object(currentBody)]);
  const {strings: oldStrings, ...oldOther} = oldResources;
  const {strings: newStrings, ...newOther} = currentResources;
  assert.deepEqual(newOther, oldOther);
  assertBasicTableMarkStrings(oldStrings, newStrings);
  const before = commands({ops: oldOps, ...oldResources});
  const after = commands({ops: currentOps, ...currentResources});
  const indices = imageText.map(text => before.findIndex(op => op[0] === 'fillText' && op[1] === text));
  assert.ok(indices.every(i => i >= 0));
  assert.deepEqual(indices.map(i => before[i][3]), [632.9874877929688, 632.9874877929688]);
  const ref = oldResources.images.indexOf(imageHash);
  assert.ok(ref >= 0);
  const pictures = before.map((op, i) => op[0] === 'image' && op[1] === ref ? i : -1).filter(i => i >= 0);
  assert.equal(pictures.length, 1);
  const [picture] = pictures;
  const image = before[picture];
  assert.deepEqual(image.slice(2), [166.5, 622.4874877929688, 64, 48]);
  assert.equal(image[3] + image[5] - before[indices[0]][3], 37.5);

  // Expected new positions for this fixture, not a global page alignment
  // rule. Compare the entire first body operation list after just these edits.
  const baseline = 674.4953002929688;
  for (const i of indices) before[i][3] = baseline;
  image[3] = baseline - image[5];
  assert.deepEqual(withoutBasicTableMarks(after), before);
}
