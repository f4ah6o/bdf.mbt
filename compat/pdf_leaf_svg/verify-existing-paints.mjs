import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {join, resolve} from 'node:path';
import {pathToFileURL} from 'node:url';

const [newRoot, oldRoot, tileDir] = process.argv.slice(2);
assert.ok(newRoot && oldRoot && tileDir && process.argv.length === 5,
  'usage: node verify-existing-paints.mjs PRODUCT_ROOT EXACT_BASE_ROOT TILE_ORACLE_OUTPUT');
async function load(root, packageName) {
  return import(pathToFileURL(resolve(root,'_build/js/debug/build/compat',packageName,packageName+'.js')));
}
const [og,ng,oc,nc,ot,nt] = await Promise.all([
  load(oldRoot,'pdf_gradient'),load(newRoot,'pdf_gradient'),load(oldRoot,'pdf_conic'),
  load(newRoot,'pdf_conic'),load(oldRoot,'pdf_tile'),load(newRoot,'pdf_tile'),
]);
const report = [];
function existing(label, old, next, oldWarnings, nextWarnings) {
  assert.deepEqual(Buffer.from(old),Buffer.from(next),label+' full PDF');
  assert.equal(oldWarnings,nextWarnings,label+' warnings');
  report.push({label,bytes:next.length,sha256:createHash('sha256').update(next).digest('hex'),warnings:nextWarnings});
}
for (let i=0;i<9;i++) existing('axial/radial '+i,og.gradient_pdf(i),ng.gradient_pdf(i),og.gradient_warnings(i),ng.gradient_warnings(i));
for (const rotated of [false,true]) {
  const bdf = oc.conic_bdf(rotated);
  assert.deepEqual(nc.conic_bdf(rotated),bdf);
  existing('conic rotated '+rotated,oc.conic_pdf(bdf),nc.conic_pdf(bdf),ot.tile_warnings(bdf),nt.tile_warnings(bdf));
}
const cases = [ot.tile_bdf(false,0),ot.tile_bdf(true,0),
  readFileSync(join(tileDir,'pptx-off-grid.bdf')),
  ...[1,2,3,4].map(i => ot.tile_bdf(false,i)),
];
for (const [i,bdf] of cases.entries()) existing('RepeatXY '+i,ot.tile_pdf(bdf),nt.tile_pdf(bdf),ot.tile_warnings(bdf),nt.tile_warnings(bdf));
console.log(JSON.stringify(report,null,2));
