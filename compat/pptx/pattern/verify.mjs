// Verify the original public sample, not arbitrary PPTX inputs.
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { resolve } from 'node:path';
import { BdfDocument, BufferSource } from '@bdfkit/core';
import { PNG } from 'pngjs';

const dir = resolve(process.argv[2] ?? '_scratch/pptx-pattern-public');
const result = JSON.parse(await readFile(resolve(dir, 'features.json'), 'utf8'));
assert.equal(result.input.sha256, 'e813bdd7cf7e896b5c4176dc5dfb53965d06197e66d3e9bfcd142826ef9cdc88');
const images = {};
for (const side of ['upstream', 'moon']) {
  const page = result[side].manifest.views[0].pages[4];
  const body = result[side].objects.find(o => o.hash === page.layers.at(-1).obj);
  const doc = await BdfDocument.open(new BufferSource(new Uint8Array(await readFile(resolve(dir, `features-${side}.bdf`)))));
  images[side] = [];
  assert.equal(body.object.images.length, 2);
  assert.equal(body.object.paints.filter(p => p.kind === 3).length, 1);
  assert.ok(body.commands.some(c => c.op === 'clipPath'));
  assert.ok(body.commands.some(c => c.op === 'image'));
  for (const hash of body.object.images) images[side].push(PNG.sync.read(Buffer.from(await doc.part(hash))));
}
for (let i = 0; i < 2; i++) {
  const a = images.upstream[i], b = images.moon[i];
  assert.equal(a.width, b.width);
  assert.equal(a.height, b.height);
  assert.deepEqual(a.data, b.data, 'decoded image pixels must match independently executed upstream');
}
function colors(image) {
  const counts = {};
  for (let i = 0; i < image.data.length; i += 4) {
    const color = [...image.data.subarray(i, i + 4)].join(',');
    counts[color] = (counts[color] ?? 0) + 1;
  }
  return counts;
}
assert.equal(images.moon[0].width, 8);
assert.equal(images.moon[0].height, 8);
assert.deepEqual(colors(images.moon[0]), { '68,114,196,255': 2, '255,255,255,255': 62 });
assert.equal(images.moon[1].width, 32);
assert.equal(images.moon[1].height, 32);
assert.deepEqual(colors(images.moon[1]), { '40,80,160,255': 512, '255,200,0,255': 512 });
console.log('PPTX public sample: Pattern, clipped image, tile/checker pixels and colors PASS');
const upstream = PNG.sync.read(await readFile(resolve(dir, 'features-upstream.png')));
const moon = PNG.sync.read(await readFile(resolve(dir, 'features-moon.png')));
assert.equal(moon.width, upstream.width);
assert.equal(moon.height, upstream.height);
for (const [name, x, y, w, h] of [['dots', 45, 130, 165, 35], ['checker', 290, 145, 110, 65]]) {
  for (let row = y; row < y + h; row++) {
    const start = (row * moon.width + x) * 4;
    assert.deepEqual(moon.data.subarray(start, start + w * 4), upstream.data.subarray(start, start + w * 4), `${name} interior row ${row}`);
  }
  console.log(`${name}: ${w * h} interior pixels exact`);
}
