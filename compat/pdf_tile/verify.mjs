import assert from 'node:assert/strict';
import {spawnSync} from 'node:child_process';
import {mkdirSync, readFileSync, writeFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {join, resolve} from 'node:path';
import {fileURLToPath, pathToFileURL} from 'node:url';
import {inflateSync} from 'node:zlib';
import {PNG} from 'pngjs';
import {tile_bdf, tile_pdf, tile_warnings, tile_pptx_bdf, tile_pptx_paint, tile_pptx_png} from '../../_build/js/debug/build/compat/pdf_tile/pdf_tile.js';

const [oracle, directory, baselineModule] = process.argv.slice(2);
assert.ok(oracle && directory && process.argv.length <= 5, 'usage: node verify.mjs ORACLE NEW_OUTPUT_DIR [BASELINE_JS]');
mkdirSync(directory, {mode: 0o700});
const baseline = baselineModule ? await import(pathToFileURL(resolve(baselineModule))) : null;

function run(command, args) {
  const p = spawnSync(command, args, {timeout: 15000, encoding: 'utf8'});
  assert.equal(p.status, 0, p.error?.message ?? p.stderr);
}

function stream(pdf, tag) {
  const text = pdf.toString('latin1');
  const at = text.indexOf(tag);
  assert.ok(at > 0, 'missing ' + tag);
  const objectAt = text.lastIndexOf(' obj\n', at);
  const start = objectAt < 0 ? 0 : objectAt + 5;
  const marker = text.indexOf('\nstream\n', at);
  assert.ok(start < at && marker > at);
  const header = text.slice(start, marker);
  const len = Number(/\/Length\s+(\d+)/.exec(header)?.[1]);
  assert.ok(Number.isSafeInteger(len) && len > 0);
  const bytes = pdf.subarray(marker + 8, marker + 8 + len);
  return {header, bytes, decoded: header.includes('/FlateDecode') ? inflateSync(bytes) : bytes};
}

function cell(pdf) {
  const s = stream(pdf, '/PatternType 1');
  assert.match(s.header, /\/PaintType 1\s+\/TilingType 1/);
  assert.match(s.header, /\/XStep 8\s+\/YStep 8/);
  assert.match(s.header, /\/BBox \[0 0 8 8\]/);
  const reMatrix = /\/Matrix \[([^\]]+)\]/;
  const matrix = reMatrix.exec(s.header)[1].trim().split(/\s+/).map(Number);
  const operators = s.decoded.toString();
  assert.match(operators, /8 0 0 -8 0 8 cm/);
  assert.match(operators, /\/\w+ Do/);
  return {matrix, reMatrix};
}

function pixels(pdf, prefix, scale = 1) {
  run('pdftoppm', ['-r', String(scale*72), '-png', '-singlefile', pdf, prefix]);
  const read = PNG.sync.read(readFileSync(prefix + '.png'));
  assert.deepEqual([read.width, read.height], [128*scale, 128*scale]);
  return (x, y) => [...read.data.subarray(4*(read.width*y + x), 4*(read.width*y+x)+3)];
}

const examples = [];
function compare(label, bdf, matrix, coordinates, scale = 1) {
  const base = join(directory, label);
  const moon = Buffer.from(tile_pdf(bdf));
  assert.equal(tile_warnings(bdf), '');
  writeFileSync(base + '.bdf', bdf, {flag:'wx'});
  writeFileSync(base + '-moon.pdf', moon, {flag:'wx'});
  run(oracle, [base + '.bdf', base + '-go.pdf']);
  const go = readFileSync(base + '-go.pdf');
  assert.deepEqual(cell(moon).matrix, matrix);
  assert.deepEqual(cell(go).matrix, matrix);
  assert.ok(!moon.includes('/SMask'));
  const mp = pixels(base + '-moon.pdf', base + '-moon', scale);
  const gp = pixels(base + '-go.pdf', base + '-go', scale);
  const samples = coordinates.map(([x,y]) => {
    const rgb = mp(x,y);
    assert.deepEqual(rgb, gp(x,y), label + ' @ ' + [x,y]);
    return {x,y,rgb};
  });
  examples.push({label, matrix, bdfSha256: createHash('sha256').update(bdf).digest('hex'), samples});
  return {base, moon, samples, mp};
}

const rect = compare('rect', Buffer.from(tile_bdf(false,0)), [1.5,0,0,-1.5,7,119],
  [[21,23],[28,23],[21,30],[28,30],[33,35],[1,1],[3,13],[60,37]]);
assert.equal(new Set(rect.samples.slice(0,4).map(s => s.rgb.join(','))).size, 4);
assert.deepEqual(rect.samples[0].rgb, rect.samples[4].rgb, 'period repeats in both axes');
assert.deepEqual(rect.mp(1,1), [1,2,4]);
assert.deepEqual(rect.mp(60,37), [255,255,255]);
const rot = compare('rotate-path-clip', Buffer.from(tile_bdf(true,0)), [0,-1.5,-1.5,0,94,106],
  [[73,35],[77,45],[67,53],[81,55],[45,37],[90,45],[1,1]]);
assert.ok(rot.samples.slice(0,4).every(s => s.rgb.join(',') !== '255,255,255'));
assert.deepEqual(rot.mp(45,37), [255,255,255]);
assert.deepEqual(rot.mp(90,45), [255,255,255]);
assert.deepEqual(rot.mp(1,1), [1,2,4]);

const pptx = join(directory, 'off-grid.pptx');
run('python3', [fileURLToPath(new URL('./pptx_fixture.py', import.meta.url)), pptx]);
const pptxBdf = Buffer.from(tile_pptx_bdf(readFileSync(pptx)));
assert.deepEqual(JSON.parse(tile_pptx_paint(pptxBdf)), {repeat:0, matrix:[0.75,0,0,0.75,37,73]});
const tile = PNG.sync.read(Buffer.from(tile_pptx_png(pptxBdf)));
assert.deepEqual([tile.width, tile.height], [8,8]);
let dots = 0;
for (let i = 0; i < tile.data.length; i += 4) {
  const c = [...tile.data.subarray(i,i+4)];
  assert.ok(c.toString() === '224,20,46,255' || c.toString() === '255,241,176,255');
  if (c[1] === 20) dots++;
}
assert.equal(dots, 2);
const slide = compare('pptx-off-grid', pptxBdf, [0.75,0,0,-0.75,37,55],
  [[173,316],[177,316],[197,316],[185,328],[152,312],[145,316],[341,316]], 4);
const [dark, light] = [slide.mp(173,316), slide.mp(177,316)];
assert.ok(dark[1] + 100 < light[1], 'off-grid foreground differs from nearby background');
assert.deepEqual(slide.mp(173,316), slide.mp(197,316), 'same foreground at next tile');
assert.deepEqual(slide.mp(145,316), [255,255,255]);
const shifted = Buffer.from(slide.moon);
const asc = shifted.toString('latin1');
const patternAt = asc.indexOf('/PatternType 1');
const span = asc.slice(patternAt).match(/\/Matrix \[([^\]]+)\]/);
assert.ok(span);
const shiftedMatrix = span[0].replace(/\b37(\.0)?\b/, (_, tail) => '36' + (tail ?? ''));
assert.notEqual(shiftedMatrix, span[0]);
assert.equal(shiftedMatrix.length, span[0].length);
shifted.write(shiftedMatrix, patternAt + span.index, 'latin1');
writeFileSync(slide.base+'-wrong-phase.pdf', shifted, {flag:'wx'});
const wrong = pixels(slide.base+'-wrong-phase.pdf', slide.base+'-wrong-phase', 4);
assert.notDeepEqual(wrong(173,316), dark, 'a one-point incorrect origin changes the tested pixels');

function indirectBody(pdf, ref) {
  const marker = '\n'+ref+' 0 obj\n';
  const at = pdf.toString('latin1').indexOf(marker);
  assert.ok(at >= 0, 'missing object ' + ref);
  return pdf.subarray(at + marker.length);
}
function directRecord(pdf) {
  const ref = /\/Im0\s+(\d+) 0 R/.exec(pdf.toString('latin1'))?.[1];
  assert.ok(ref);
  return stream(indirectBody(pdf, ref), '/Subtype /Image');
}
function assertDirectOperators(pdf, mode, label) {
  const ref = /\/Contents (\d+) 0 R/.exec(pdf.toString('latin1'))?.[1];
  assert.ok(ref, label + ': page content reference');
  const body = indirectBody(pdf, ref);
  const end = body.indexOf('\nstream\n');
  assert.ok(end > 0, label + ': page content stream');
  const header = body.subarray(0,end).toString();
  const length = Number(/\/Length (\d+)/.exec(header)?.[1]);
  assert.ok(Number.isSafeInteger(length) && length > 0, label + ': content stream size');
  const raw = body.subarray(end+8,end+8+length);
  const ops = (header.includes('/FlateDecode') ? inflateSync(raw) : raw).toString();
  const clipped = (mode === 3 || mode === 4 || mode === 6);
  const croppedOp = '100 100 16 16 re W n\n32 0 0 -32 96 128 cm\n/Im0 Do';
  const plainOp = '16 0 0 -16 100 116 cm\n/Im0 Do';
  const at = ops.indexOf(clipped ? croppedOp : plainOp);
  assert.ok(at >= 0, label + ': distinct direct/cropped operator');
  assert.equal(ops.indexOf('/Im0 Do'), ops.lastIndexOf('/Im0 Do'), label + ': one direct draw');
  const tilingAt = ops.indexOf('/Tile0 scn');
  if (mode >= 5) {
    assert.equal(tilingAt, -1, label + ': no tile draw');
  } else {
    assert.ok(tilingAt >= 0, label + ': existing tile draw');
    assert.equal(at < tilingAt, mode === 1 || mode === 3, label + ': actual draw order');
  }
}
const sha256 = (bytes) => createHash('sha256').update(bytes).digest('hex');
const mixedDirectImages = [];
const legacyDirectImages = [];
if (baseline) {
  const controls = [
    [1, 'image-before-tile'], [2, 'image-after-tile'],
    [3, 'image-sub-before-tile'], [4, 'image-sub-after-tile'],
    [5, 'image-no-tile'], [6, 'image-sub-no-tile'],
  ];
  for (const [mode, label] of controls) {
    const bdf = Buffer.from(tile_bdf(false,mode));
    const a = Buffer.from(baseline.tile_pdf(bdf)), b = Buffer.from(tile_pdf(bdf));
    assertDirectOperators(b, mode, label);
    const warnings = tile_warnings(bdf);
    assert.equal(warnings, baseline.tile_warnings(bdf), label + ': warnings');
    const base = join(directory,label);
    writeFileSync(base+'.bdf', bdf, {flag:'wx'});
    writeFileSync(base+'-baseline.pdf', a, {flag:'wx'});
    writeFileSync(base+'-candidate.pdf', b, {flag:'wx'});
    if (mode >= 5) {
      assert.ok(!a.includes('/PatternType') && !b.includes('/PatternType'), label + ': no tile');
      assert.deepEqual(a, b, label + ': untouched legacy PDF bytes');
      legacyDirectImages.push({label, bdfSha256: sha256(bdf), pdfSha256: sha256(b), bytes: b.length, warnings});
      continue;
    }
    assert.ok(!a.includes('/PatternType 1'), label + ': legacy fallback');
    assert.deepEqual(cell(b).matrix, [1.5,0,0,-1.5,7,119], label + ': live candidate tile');
    const oldDirect = directRecord(a), newDirect = directRecord(b);
    assert.deepEqual(oldDirect, newDirect, label + ': direct XObject dictionary/stream');
    assert.ok(!newDirect.header.includes('/Interpolate true'), label + ': direct interpolation');
    const before = pixels(base+'-baseline.pdf', base+'-baseline');
    const after = pixels(base+'-candidate.pdf', base+'-candidate');
    const directColors = new Set();
    for (let y = 98; y < 118; y++) {
      for (let x = 98; x < 118; x++) {
        const now = after(x,y);
        assert.deepEqual(now, before(x,y), label + ': isolated pixels at '+[x,y]);
        directColors.add(now.join(','));
      }
    }
    assert.ok(directColors.size >= 4, label + ': colored image and blank margin must be present');
    mixedDirectImages.push({label, bdfSha256: sha256(bdf), streamSha256: sha256(newDirect.bytes), pixelsCompared: 400, warnings});
  }
  assert.equal(new Set([...mixedDirectImages, ...legacyDirectImages].map(row => row.bdfSha256)).size, 6);
  assert.equal(new Set(mixedDirectImages.map(row => row.streamSha256)).size, 1,
    'all mixed arms use the same original direct image bytes');
}
console.log(JSON.stringify({examples,mixedDirectImages,legacyDirectImages},null,2));
