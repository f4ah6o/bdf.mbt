import assert from 'node:assert/strict';
import {spawnSync} from 'node:child_process';
import {createHash} from 'node:crypto';
import {mkdirSync, readFileSync, writeFileSync} from 'node:fs';
import {join, resolve} from 'node:path';
import {pathToFileURL} from 'node:url';
import {inflateSync} from 'node:zlib';
import {PNG} from 'pngjs';
import {svg_bdf, control_bdf, fallback_bdf, export_pdf, export_warnings} from '../../_build/js/debug/build/compat/pdf_leaf_svg/pdf_leaf_svg.js';

const [oracle, out, baselineModule] = process.argv.slice(2);
assert.ok(oracle && out && baselineModule && process.argv.length === 5,
  'usage: node verify.mjs PINNED_GO_ORACLE NEW_OUTPUT_DIR BASELINE_JS');
mkdirSync(out, {mode: 0o700});
const baseline = await import(pathToFileURL(resolve(baselineModule)));
const svg = Buffer.from(`<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="10 20 64 64">
<rect x="18" y="29" width="24" height="24" fill="#C03045"/>
<circle cx="42" cy="43" r="8" fill="#2040B0"/>
</svg>`);
const jpeg = readFileSync(new URL('../pdf_jpeg/fixtures/rgb.jpg', import.meta.url));

function run(command, args) {
  const child = spawnSync(command, args, {timeout:30_000, encoding:'utf8'});
  assert.equal(child.status, 0, child.error?.message ?? child.stderr);
}
function put(name, bytes) {
  const p = join(out,name);
  writeFileSync(p, bytes, {flag:'wx'});
  return p;
}
function pixels(pdf, prefix, dpi, page = 1) {
  const name = join(out,prefix);
  run('pdftoppm',['-f', String(page), '-l', String(page), '-r', String(dpi),
    '-png', '-singlefile', pdf, name]);
  const image = PNG.sync.read(readFileSync(name + '.png'));
  return {width:image.width, height:image.height, sample(x,y) {
    assert.ok(x >= 0 && x < image.width && y >= 0 && y < image.height);
    return [...image.data.subarray(4*(image.width*y+x), 4*(image.width*y+x)+3)];
  }};
}
function object(pdf, ref) {
  const marker = '\n' + ref + ' 0 obj\n';
  const at = pdf.indexOf(marker);
  assert.ok(at >= 0, 'object ' + ref);
  return pdf.subarray(at+marker.length);
}
function stream(pdf, ref) {
  const b = object(pdf,ref), offset = b.indexOf('\nstream\n');
  assert.ok(offset > 0);
  const header = b.subarray(0,offset).toString();
  const n = Number(/\/Length\s+(\d+)/.exec(header)?.[1]);
  assert.ok(Number.isSafeInteger(n) && n > 0);
  return {header, bytes:b.subarray(offset+8,offset+8+n)};
}
function refFor(pdf,name) {
  const ref = new RegExp('/'+name+'\\s+(\\d+) 0 R').exec(pdf.toString('latin1'))?.[1];
  assert.ok(ref, name);
  return ref;
}
function direct(pdf, name) {
  const entry = stream(pdf,refFor(pdf,name));
  const maskRef = /\/SMask (\d+) 0 R/.exec(entry.header)?.[1];
  const mask = maskRef ? stream(pdf,maskRef) : null;
  return {header:entry.header.replace(/\/SMask \d+ 0 R/,'/SMask REF'),
    bytes:entry.bytes, mask};
}
const sha = (bytes) => createHash('sha256').update(bytes).digest('hex');

const bdf = Buffer.from(svg_bdf(svg));
const input = put('standalone.bdf', bdf);
put('standalone.svg',svg);
const pdf = Buffer.from(export_pdf(bdf));
assert.equal(export_warnings(bdf), '');
const candidatePdf = put('standalone-moon.pdf',pdf);
const goPath = join(out,'standalone-go.pdf');
run(oracle, [input,goPath]);
const go = readFileSync(goPath);
const xobj = direct(pdf,'Svg0');
assert.match(xobj.header,/\/Subtype \/Image.*\/Width 512 \/Height 512.*\/DeviceRGB/);
assert.match(xobj.mask.header,/\/Subtype \/Image.*\/Width 512 \/Height 512.*\/DeviceGray/);
assert.equal(inflateSync(xobj.bytes).length, 512*512*3);
assert.equal(inflateSync(xobj.mask.bytes).length, 512*512);
assert.match(go.toString('latin1'), /\/Subtype \/Image/);
assert.match(go.toString('latin1'), /\/SMask \d+ 0 R/);
const moonPixels = pixels(candidatePdf, 'standalone-moon', 288);
const goPixels = pixels(goPath, 'standalone-go', 288);
const nominal = [[100,100,[192,48,69]],[170,135,[32,64,176]],
  [192,138,[32,64,176]],[215,138,[32,64,176]],[250,50,[255,255,255]],
  [20,300,[255,255,255]],[100,202,[255,255,255]]];
const points = nominal.map(([x,y,expect]) => {
  const a = moonPixels.sample(x,y), b = goPixels.sample(x,y);
  assert.deepEqual(a,b, 'independent solid/empty sample at '+[x,y]);
  assert.ok(a.every((v,i) => Math.abs(v-expect[i]) <= 2), 'nominal paper color '+[x,y]);
  return {x,y,rgb:a};
});
assert.deepEqual([moonPixels.width,moonPixels.height,goPixels.width,goPixels.height], [384,384,384,384]);
const edges = [moonPixels,goPixels].map(p => {
  for (let x=44;x<=52;x++) if (p.sample(x,75)[1]<150) return x;
  return null;
});
assert.ok(edges.every(v => v !== null && Math.abs(v-48) <= 1), 'expected left edge');
assert.ok(Math.abs(edges[0]-edges[1]) <= 1,'fixed maximum 1 final-pixel edge delta');

const legacy = Buffer.from(baseline.export_pdf(bdf));
assert.ok(!legacy.includes('/Subtype /Image'));
assert.equal(baseline.export_warnings(bdf), 'image '+sha(svg).slice(0,32)+' is omitted: only JPEG images are supported');
let exactLegacy;
const mixed = [];
for (const mode of [0,1,2]) {
  const label = ['no-svg','svg-first','svg-last'][mode];
  const input = Buffer.from(control_bdf(svg,jpeg,mode));
  const basePdf = Buffer.from(baseline.export_pdf(input));
  const newPdf = Buffer.from(export_pdf(input));
  const a = put(label+'-base.pdf',basePdf), b = put(label+'-moon.pdf',newPdf);
  put(label+'.bdf',input);
  const warnings = export_warnings(input);
  if (!mode) {
    assert.deepEqual(newPdf,basePdf);
    assert.equal(warnings,baseline.export_warnings(input));
    exactLegacy = {pdfSha256:sha(newPdf), bytes:newPdf.length,warnings};
    continue;
  }
  assert.equal(warnings,'');
  assert.equal(baseline.export_warnings(input),'image '+sha(svg).slice(0,32)+' is omitted: only JPEG images are supported');
  for (const name of ['Im0','Im1']) assert.deepEqual(direct(basePdf,name),direct(newPdf,name),name);
  assert.match(direct(newPdf,'Im1').header, /\/DCTDecode/);
  const before = pixels(a,label+'-base',72), after = pixels(b,label+'-moon',72);
  for (const [x,y,w,h] of [[8,70,28,28],[78,78,28,28],[109,4,8,8]]) {
    for (let dy=0;dy<h;dy++) for (let dx=0;dx<w;dx++) {
      assert.deepEqual(after.sample(x+dx,y+dy),before.sample(x+dx,y+dy),label+' legacy pixels');
    }
  }
  const second = pixels(b,label+'-moon-p2',72,2);
  assert.deepEqual(second.sample(67,71),[223,151,162]); // 50% red fill over paper.
  assert.deepEqual(second.sample(50,54),[255,255,255]);
  const paper2 = pixels(a,label+'-base-p2',72,2);
  assert.deepEqual(paper2.sample(67,71),[255,255,255]);
  mixed.push({label,imageSha256:[sha(direct(newPdf,'Im0').bytes),sha(direct(newPdf,'Im1').bytes)],
    page2Paint:second.sample(67,71)});
}
const fallback = [];
const expectedWarning = 'image '+sha(svg).slice(0,32)+' is omitted: only JPEG images are supported';
for (const [operation, kind] of [[1,'crop'], [2,'rotation']]) {
  const pure = Buffer.from(fallback_bdf(svg,operation,0));
  assert.deepEqual(Buffer.from(export_pdf(pure)),Buffer.from(baseline.export_pdf(pure)));
  assert.equal(baseline.export_warnings(pure),expectedWarning);
  assert.equal(export_warnings(pure),expectedWarning);
  for (const order of [-1,+1]) {
    const active = Buffer.from(fallback_bdf(svg,operation,order));
    const omitted = Buffer.from(fallback_bdf(svg,operation === 1 ? 0 : 3,order));
    assert.deepEqual(Buffer.from(export_pdf(active)),Buffer.from(export_pdf(omitted)));
    assert.equal(export_warnings(active),expectedWarning);
    assert.equal(baseline.export_warnings(active),expectedWarning);
    assert.equal(export_warnings(omitted),'');
    fallback.push({kind,order,legacyOnlySha256:sha(export_pdf(pure)), withValidSha256:sha(export_pdf(active))});
  }
}
const unknownSvg = Buffer.from(svg.toString().replace('<circle ','<ellipse '));
const unsupported = Buffer.from(svg_bdf(unknownSvg));
assert.deepEqual(Buffer.from(export_pdf(unsupported)),Buffer.from(baseline.export_pdf(unsupported)));
assert.equal(export_warnings(unsupported),baseline.export_warnings(unsupported));
console.log(JSON.stringify({svgSha256:sha(svg), bdfSha256:sha(bdf),points,edges,exactLegacy,mixed,fallback,
  unsupportedSvg:{pdfSha256:sha(export_pdf(unsupported)),warnings:export_warnings(unsupported)}},null,2));
