// Decode generated PNGs with pngjs, an independent PNG/zlib implementation.
import assert from 'node:assert/strict';
import { PNG } from 'pngjs';
import { png_fixture } from '../../_build/js/debug/build/compat/rowenc/rowenc.js';

const expected = [
  [0,0,0,0, 31,63,127,128, 255,100,10,255, 179,153,127,10, 170,85,0,3, 227,227,227,9],
  [0,0,0,255, 127,127,127,255, 128,128,128,255, 255,255,255,255, 128,128,128,255, 1,1,1,255],
  [0,0,0,255, 0,0,0,255, 255,255,255,255, 255,255,255,255, 255,255,255,255, 0,0,0,255],
  [0,0,0,255, 0,0,0,255, 255,255,255,255, 255,255,255,255, 255,255,255,255, 0,0,0,255],
];
for (let kind = 0; kind < expected.length; kind++) {
  const bytes = Buffer.from(png_fixture(kind));
  const image = PNG.sync.read(bytes, { checkCRC: true });
  assert.equal(image.width, 3);
  assert.equal(image.height, 2);
  assert.deepEqual([...image.data], expected[kind]);
  assert.equal(bytes.toString('ascii', 37, 41), 'pHYs');
  assert.equal(bytes.readUInt32BE(41), 3780);
  assert.equal(bytes.readUInt32BE(45), 3780);
  assert.equal(bytes[49], 1);
}
console.log('rowenc PNG: pngjs decoded RGBA, gray and both bilevel inputs with valid CRC and DPI');
