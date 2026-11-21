import assert from 'node:assert/strict';
import test from 'node:test';
import {mkdtempSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {spawnSync} from 'node:child_process';
import {capturePss} from './memory.mjs';

const clean=JSON.parse(readFileSync(new URL('./2026-11-21-linux-x64.raw.json',import.meta.url)));
const report=new URL('./report.mjs',import.meta.url);
const file='pair.pdf';
const isMemory=row=>row.kind==='memory'&&row.file===file;
const forSide=(raw,side)=>raw.rows.find(row=>isMemory(row)&&row.side===side);
function replay(raw) {
  const path=mkdtempSync(join(tmpdir(),'bdf-report-check.'));
  try {
    const input=join(path,'raw.json');
    writeFileSync(input,JSON.stringify(raw));
    return spawnSync(process.execPath,[report.pathname,input],{encoding:'utf8',timeout:5000});
  }finally{rmSync(path,{recursive:true});}
}
const decoded=result=>{
  assert.equal(result.status,0,result.stderr);
  return JSON.parse(result.stdout);
};
const expected=decoded(replay(clean));

test('valid memory replay depends on readings, not legacy comparable flags',()=>{
  const raw=structuredClone(clean);
  for(const row of raw.rows.filter(isMemory))row.comparable=false;
  assert.deepEqual(decoded(replay(raw)),expected);
});

const edits={
  'missing baseline':raw=>{forSide(raw,'go').baseline=null;},
  'non-finite retained':raw=>{forSide(raw,'go').retained.pssKiB=Infinity;},
  'empty trace':raw=>{forSide(raw,'go').trace=[];},
  'malformed trace entry':raw=>{forSide(raw,'go').trace[0]=null;},
  'malformed trace time':raw=>{forSide(raw,'go').trace[0].ms='invalid';},
  'role changes inside an arm':raw=>{forSide(raw,'go').trace[1].roles.renderer+=1;},
  'role mismatch across arms':raw=>{
    const r=forSide(raw,'go');
    for(const x of [r.baseline,r.retained,...r.trace])x.roles.renderer+=1;
  },
  'missing isolated browser role':raw=>{
    for(const r of raw.rows.filter(isMemory))for(const x of [r.baseline,r.retained,...r.trace])delete x.roles.renderer;
  },
  'duplicate replacing a required arm':raw=>{forSide(raw,'moon').side='go';},
  'duplicate additional arm':raw=>{raw.rows.push(structuredClone(forSide(raw,'go')));},
  'missing arm':raw=>{raw.rows=raw.rows.filter(r=>!isMemory(r)||r.side!=='empty');},
  'recorded PSS exception':raw=>{forSide(raw,'go').failure='baseline: EACCES';},
};
for(const [name,edit] of Object.entries(edits))test(name+' yields N/A only for memory',()=>{
  const raw=structuredClone(clean);
  edit(raw);
  const summary=decoded(replay(raw));
  assert.equal(summary.cases[file].memory.status,'N/A');
  assert.deepEqual(summary.cases[file].timing,expected.cases[file].timing);
  assert.deepEqual(summary.cases['pair.docx'],expected.cases['pair.docx']);
});

test('boundary read exceptions are captured without throwing',()=>{
  const failures=[];
  const reader=()=>{throw new Error('EACCES');};
  assert.equal(capturePss(reader,failures,'baseline'),null);
  assert.equal(capturePss(reader,failures,'retained'),null);
  assert.deepEqual(failures,['baseline: Error: EACCES','retained: Error: EACCES']);
});

test('cold HTTP partial response is rejected despite matching byte count',()=>{
  const raw=structuredClone(clean);
  raw.rows.find(row=>row.kind==='time').requests[0].status=206;
  const result=replay(raw);
  assert.notEqual(result.status,0);
  assert.match(result.stderr,/cold response must be HTTP 200/);
});
