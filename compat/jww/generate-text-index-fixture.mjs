// Deterministic synthetic JWW text cases, using the MIT-licensed old fixture's
// version-300 header. The figure records below contain only synthetic text.
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const input = new URL('./fixtures/old.jww', import.meta.url);
const output = new URL('./fixtures/text-index.jww', import.meta.url);
const original = readFileSync(input);
assert.equal(createHash('sha256').update(original).digest('hex'),
  '62326f08c4fa33ce32ababbe99dfe3ff27f95c6f64e8fafeb9c699c2e3c38584');
const firstList = 4381;
assert.equal(original.subarray(firstList, firstList + 8).toString('hex'), '0800ffff00000800');
assert.equal(original.subarray(firstList + 8, firstList + 16).toString(), 'CDataSen');
const header = Buffer.from(original.subarray(0, firstList));
// Header group 0 begins at offset 21; layer states begin 20 bytes later.
// Layer 0 stays visible and layer 1 is hidden.
assert.equal(header.readUInt32LE(21), 3);
assert.equal(header.readUInt32LE(41), 3);
assert.equal(header.readUInt32LE(49), 2);
header.writeUInt32LE(0, 49);

const u16 = n => { const b = Buffer.alloc(2); b.writeUInt16LE(n); return b; };
const u32 = n => { const b = Buffer.alloc(4); b.writeUInt32LE(n); return b; };
const f64 = n => { const b = Buffer.alloc(8); b.writeDoubleLE(n); return b; };
const str = value => {
  const b = Buffer.from(value, 'ascii');
  assert.ok(b.length < 255 && b.toString('ascii') === value);
  return Buffer.concat([Buffer.from([b.length]), b]);
};
const cases = [
  { text: 'VISIBLE', layer: 0, height: 3 },
  { text: 'HIDDEN', layer: 1, height: 3 },
  { text: '   ', layer: 0, height: 3 },
  { text: '^@synthetic.bmp', layer: 0, height: 3 },
  { text: 'ZEROHEIGHT', layer: 0, height: 0 },
];
export function makeTextIndexFixture(control = '') {
  const selected = cases.map(item => ({ ...item }));
  if (control === 'visible-layer') selected[1].layer = 0;
  else if (control === 'nonblank') selected[2].text = 'SPACE';
  else if (control === 'ordinary-text') selected[3].text = 'synthetic.bmp';
  else if (control === 'positive-height') selected[4].height = 3;
  else if (control !== '') throw new Error(`unknown JWW fixture control: ${control}`);
  const chunks = [header, u16(selected.length)];
  for (const [index, item] of selected.entries()) {
    chunks.push(index === 0
      ? Buffer.concat([u16(0xffff), u16(0), u16(9), Buffer.from('CDataMoji')])
      : u16(0x8001));
    chunks.push(u32(0), Buffer.from([1]), u16(1), u16(item.layer), u16(0), u16(0));
    chunks.push(f64(10), f64(10 + index * 8), f64(90), f64(10 + index * 8));
    chunks.push(u32(0), f64(2), f64(item.height), f64(0), f64(0));
    chunks.push(str(''), str(item.text));
  }
  chunks.push(u16(0)); // empty block-definition list
  return Buffer.concat(chunks);
}
if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const fixture = makeTextIndexFixture();
  if (process.argv.includes('--write')) {
    writeFileSync(output, fixture);
    console.log(`wrote ${fixture.length} synthetic JWW bytes`);
  } else {
    assert.deepEqual(readFileSync(output), fixture, 'generated JWW fixture differs');
    console.log('synthetic JWW text fixture matches generator');
  }
}
