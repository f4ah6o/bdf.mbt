import assert from 'node:assert/strict';
import { mkdtempSync, rmSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';
import { execFileSync } from 'node:child_process';
import { test } from 'node:test';
const run = (script,...args) => execFileSync(process.execPath, [`compat/conformance/minimal/${script}.mjs`,...args],{timeout:15000,stdio:'pipe'});
test('reproducible minimal comparison keeps differences and refuses drift', () => {
 const root=mkdtempSync(join(tmpdir(),'bdf-minimal-'));
 try {
  const inputs=join(root,'inputs'),candidate=join(root,'candidate.json'),report=join(root,'report.json');
  execFileSync('python3',['compat/conformance/minimal/generate.py',inputs],{timeout:5000});
  run('run',inputs,candidate);run('compare',candidate,report);
  const actual=JSON.parse(readFileSync(report,'utf8'));
  assert.equal(actual.results.length,42);assert.equal(actual.matches,17);assert.equal(actual.differences,25);
  assert.throws(()=>run('compare',candidate,report)); // no overwrite
  const rows=JSON.parse(readFileSync(candidate,'utf8'));
  for (const [name, value] of [['missing', undefined], ['null', null], ['empty', {}], ['array', []], ['bad-verdict', {open:'unknown'}], ['missing-parts', {open:'ok'}]]) {
    const incomplete = structuredClone(rows);
    const row = incomplete.find(r => r.id === 'layer-null');
    if (value === undefined) delete row.actual; else row.actual = value;
    const path = join(root, `observation-${name}.json`);
    writeFileSync(path, JSON.stringify(incomplete));
    assert.throws(()=>run('compare',path,join(root,`observation-${name}-out.json`)));
  }
  const complete = rows.find(r => r.id === 'part-complete');
  assert.equal(complete.actual.open, 'ok');
  assert.equal(complete.actual.parts, 1);
  assert.equal(complete.actual.reads.length, 1);
  for (const mutation of ['missing', 'empty', 'extra', 'all-parts']) {
    const incomplete = structuredClone(rows);
    const observation = incomplete.find(r => r.id === 'part-complete').actual;
    if (mutation === 'missing') delete observation.reads;
    if (mutation === 'empty') observation.reads = [];
    if (mutation === 'extra') observation.reads.push(structuredClone(observation.reads[0]));
    if (mutation === 'all-parts') { delete observation.reads; observation.allParts = true; }
    const path = join(root, `read-coverage-${mutation}.json`);
    writeFileSync(path, JSON.stringify(incomplete));
    assert.throws(()=>run('compare',path,join(root,`read-coverage-${mutation}-out.json`)));
  }
  const sheet = rows.find(r => r.id === 'sheet-valid');
  assert.equal(sheet.actual.open, 'ok');
  assert.ok(sheet.actual.views.length > 0);
  const missingViews = structuredClone(rows);
  delete missingViews.find(r => r.id === 'sheet-valid').actual.views;
  writeFileSync(join(root,'missing-views.json'),JSON.stringify(missingViews));
  assert.throws(()=>run('compare',join(root,'missing-views.json'),join(root,'missing-views-out.json')));
  rows[0].sha256='0'.repeat(64);writeFileSync(join(root,'drift.json'),JSON.stringify(rows));
  assert.throws(()=>run('compare',join(root,'drift.json'),join(root,'drift-out.json')));
  rows.pop();writeFileSync(join(root,'missing.json'),JSON.stringify(rows));
  assert.throws(()=>run('compare',join(root,'missing.json'),join(root,'missing-out.json')));
  const manifest=JSON.parse(readFileSync(join(inputs,'manifest.json'),'utf8'));
  manifest[0].input='../escape.bin';writeFileSync(join(inputs,'manifest.json'),JSON.stringify(manifest));
  assert.throws(()=>run('run',inputs,join(root,'bad-path.json')));
 }finally{rmSync(root,{recursive:true,force:true});}
});
