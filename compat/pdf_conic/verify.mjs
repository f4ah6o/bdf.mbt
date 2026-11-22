import assert from 'node:assert/strict';
import {spawnSync} from 'node:child_process';
import {mkdirSync, readFileSync, writeFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {join} from 'node:path';
import {inflateSync} from 'node:zlib';
import {PNG} from 'pngjs';
import {conic_bdf, conic_pdf} from '../../_build/js/debug/build/compat/pdf_conic/pdf_conic.js';

const [oracle, directory] = process.argv.slice(2);
assert.ok(oracle && directory && process.argv.length === 4, 'usage: node verify.mjs ORACLE NEW_OUTPUT_DIR');
mkdirSync(directory, {mode: 0o700});

function run(command, args) {
  const p = spawnSync(command, args, {timeout: 10000, encoding: 'utf8'});
  assert.equal(p.status, 0, p.error?.message ?? p.stderr);
}

function mesh(pdf) {
  const ascii = pdf.toString('latin1');
  const at = ascii.indexOf('/ShadingType 4');
  assert.ok(at > 0 && ascii.indexOf('/ShadingType 4', at + 1) === -1);
  const open = ascii.lastIndexOf('<<', at);
  const stream = ascii.indexOf('stream\n', at);
  const header = ascii.slice(open, stream);
  const len = Number(/\/Length\s+(\d+)/.exec(header)?.[1]);
  assert.ok(Number.isSafeInteger(len) && len > 0);
  const decode = /\/Decode\s*\[([^\]]+)\]/.exec(header)[1].trim().split(/\s+/).map(Number);
  assert.equal(decode.length, 10);
  assert.match(header, /\/ColorSpace\s+\/DeviceRGB/);
  for (const [name, bits] of [['Coordinate', 32], ['Component', 8], ['Flag', 8]]) {
    assert.match(header, new RegExp('/BitsPer' + name + '\\s+' + bits + '\\b'));
  }
  const payload = pdf.subarray(stream + 7, stream + 7 + len);
  const vertices = header.includes('/FlateDecode') ? inflateSync(payload) : payload;
  assert.equal(vertices.length, 6480);
  return {decode, vertices};
}

function pixels(pdf, prefix) {
  run('pdftoppm', ['-r', '72', '-png', '-singlefile', pdf, prefix]);
  const png = PNG.sync.read(readFileSync(prefix + '.png'));
  assert.deepEqual([png.width, png.height], [128, 128]);
  return (x, y) => [...png.data.subarray(4 * (png.width * y + x), 4 * (png.width * y + x) + 3)];
}

const evidence = [];
for (const transformed of [false, true]) {
  const id = transformed ? 'rotate-clip-path' : 'axes-rectangle';
  const base = join(directory, id);
  const bdf = Buffer.from(conic_bdf(transformed));
  const mpdf = Buffer.from(conic_pdf(bdf));
  writeFileSync(base + '.bdf', bdf, {flag: 'wx'});
  writeFileSync(base + '-moon.pdf', mpdf, {flag: 'wx'});
  run(oracle, [base + '.bdf', base + '-go.pdf']);
  const expected = mesh(readFileSync(base + '-go.pdf'));
  const actual = mesh(mpdf);
  assert.deepEqual(actual.decode, expected.decode);
  const center = transformed ? 24 : 64;
  assert.deepEqual(actual.decode, [center - 32768, center + 32768, center - 32768, center + 32768, 0, 1, 0, 1, 0, 1]);
  for (let t = 0; t < 180; t++) {
    const at = t * 36;
    for (let n = 0; n < 3; n++) assert.equal(actual.vertices[at + n * 12], 0, 'independent triangle');
    assert.equal(actual.vertices.readUInt32BE(at + 1), 0x80000000);
    assert.equal(actual.vertices.readUInt32BE(at + 5), 0x80000000);
  }
  assert.deepEqual(actual.vertices, expected.vertices, id + ' exact fixed-Go independent vertices');
  assert.deepEqual([...actual.vertices.subarray(21, 24)], [255, 20, 0], 'first seam edge has first color');
  assert.deepEqual([...actual.vertices.subarray(-3)], [0, 250, 75], 'last seam edge has last color');
  const gp = pixels(base + '-go.pdf', base + '-go');
  const mp = pixels(base + '-moon.pdf', base + '-moon');
  const sourceInk = [1, 2, 4];
  assert.deepEqual(mp(1, 1), sourceInk, 'restored solid fill remains visible outside clip');
  assert.deepEqual(gp(1, 1), sourceInk);
  const coords = transformed
    ? [[80, 28], [80, 63], [63, 45], [97, 45], [62, 29], [59, 45], [101, 45], [80, 20]]
    : [[64, 23], [64, 105], [23, 64], [105, 64], [105, 62], [105, 66], [2, 50], [125, 78]];
  const sentinels = coords.map(([x, y]) => {
    const go = gp(x, y), moon = mp(x, y);
    assert.deepEqual(moon, go, id + ' sentinel ' + [x, y]);
    return {x, y, rgb: moon};
  });
  assert.equal(new Set(sentinels.slice(0, 4).map(r => r.rgb.join(','))).size, 4, 'check four distinct axial colors');
  if (!transformed) {
    assert.ok(sentinels[4].rgb[1] > 150 && sentinels[5].rgb[0] > 150, 'seam is not interpolated across');
  }
  assert.deepEqual(sentinels.at(-1).rgb, [255, 255, 255], 'outside the fill or clip is white');
  evidence.push({id, bdfSha256: createHash('sha256').update(bdf).digest('hex'), meshSha256: createHash('sha256').update(actual.vertices).digest('hex'), sentinels});
}
console.log(JSON.stringify(evidence, null, 2));
