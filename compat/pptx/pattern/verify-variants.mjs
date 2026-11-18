import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { resolve } from 'node:path';
import { PNG } from 'pngjs';
const root = resolve(process.argv[2] ?? '_scratch/pptx-pattern-public-variants');
async function report(name) { return JSON.parse(await readFile(resolve(root, name + '.json'), 'utf8')); }
async function exact(name, dx = 0, dy = 0) {
  const sides = await Promise.all(['upstream', 'moon'].map(async s => PNG.sync.read(await readFile(resolve(root, `${name}-${s}.png`)))));
  assert.equal(sides[0].width, sides[1].width);
  assert.equal(sides[0].height, sides[1].height);
  for (const [x, y, w, h] of [[45, 130, 165, 35], [290, 145, 110, 65]]) {
    for (let row = y + dy; row < y + dy + h; row++) {
      const start = (row * sides[0].width + x + dx) * 4;
      assert.deepEqual(sides[0].data.subarray(start, start + w * 4), sides[1].data.subarray(start, start + w * 4), `${name} row ${row}`);
    }
  }
}
for (const name of ['features', 'explicit-pct5', 'swapped-colors', 'theme-colors', 'alpha-white-no-shadow']) await exact(name);
await exact('offset-no-shadow', 72, 36);
for (const [name, message, images, patterns] of [
  ['unsupported-pct50', 'unsupported preset pct50', 1, 0],
  ['missing-image', 'missing or external image relationship', 1, 1],
  ['tile-image', 'only unmodified stretch', 1, 1],
  ['rot-false', 'non-rotating image fills', 1, 1],
  ['rot-zero', 'non-rotating image fills', 1, 1],
  ['no-fill', null, 0, 0],
]) {
  const r = (await report(name)).moon;
  if (message) assert.ok(r.warnings.some(w => w.includes(message)), name);
  const body = r.objects.find(o => o.hash === r.manifest.views[0].pages[4].layers.at(-1).obj);
  assert.equal(body.object.images.length, images, name);
  assert.equal(body.object.paints.filter(p => p.kind === 3).length, patterns, name);
}
console.log('PPTX controlled fill variants and explicit omission guards PASS; original alpha/offset effects differences are not parity passes');
