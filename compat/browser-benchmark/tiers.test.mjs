import assert from 'node:assert/strict';
import test from 'node:test';
import {mkdtempSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {spawnSync} from 'node:child_process';
import {tierCases,requireImageGeometry} from './tiers.mjs';

const raw=JSON.parse(readFileSync(new URL('./2026-11-21-medium.raw.json',import.meta.url)));
const reporter=new URL('./report.mjs',import.meta.url);
function mutated(fn){
  const copy=structuredClone(raw);fn(copy);
  const dir=mkdtempSync(join(tmpdir(),'bdf-tier-negative.'));
  try{
    const file=join(dir,'raw.json');
    writeFileSync(file,JSON.stringify(copy));
    return spawnSync(process.execPath,[reporter.pathname,file],{encoding:'utf8',timeout:5000});
  }finally{rmSync(dir,{recursive:true});}
}

test('synthetic tiers bound real input bytes and expanded repeated placements',()=>{
  for(const [tier,n,images] of [['medium',24,4],['large',72,12]]){
    const cases=tierCases(tier);
    assert.deepEqual(Object.keys(cases),['pdf','docx','pptx'].map(ext=>tier+'.'+ext));
    for(const {plan,bytes} of Object.values(cases)){
      assert.equal(plan.pages,n);
      assert.equal(plan.embeddedImages,images);
      assert.equal(plan.expanded,plan.imageWidth*plan.imageHeight*4*n);
      assert.ok(plan.expanded<=32*2**20 && bytes.length<=8*2**20);
      assert.ok(bytes.length>(tier==='large'?2500000:350000));
    }
  }
});

test('real Word image position discrepancy is excluded even with equal ink count',()=>{
  const word=raw.admissions['medium.docx'];
  assert.equal(word.admitted,false);
  assert.equal(word.sides.go.ink[0].count,word.sides.moon.ink[0].count);
  assert.deepEqual(word.sides.go.ink[0].box,[90,95,108,80]);
  assert.deepEqual(word.sides.moon.ink[0].box,[90,89,108,80]);
  assert.throws(()=>requireImageGeometry(word.sides,raw.inputs['medium.docx'].plan),/marker positions differ/);
  const r=mutated(()=>{});
  assert.equal(r.status,0,r.stderr);
  const out=JSON.parse(r.stdout);
  assert.equal(out.cases['medium.docx'].status,'not-comparable');
  assert.deepEqual(out.cases['medium.docx'].timing,{});
  assert.deepEqual(out.cases['medium.docx'].memory,{});
  assert.equal(out.cases['medium.pdf'].timing.go.cold.n,3);
  assert.equal(out.cases['medium.pptx'].timing.moon.warm.n,9);
});

for(const [name, mutation, reason] of [
  ['unadmitted timing cannot be pooled',x=>{x.rows.push({...x.rows.find(r=>r.kind==='time'),file:'medium.docx'});},/unqualified measurement must not be pooled/],
  ['shifted marker invalidates admission',x=>{x.admissions['medium.pdf'].sides.moon.ink[0].box[1]+=1;},/unexpected marker position/],
  ['missing reachable images invalidates admission',x=>{x.admissions['medium.pdf'].sides.moon.checked.imagesUsed=3;},/missing reachable image resources/],
  ['incorrect image expansion claims fail',x=>{x.inputs['medium.pdf'].plan.expanded-=1;},/Expected values to be strictly deep-equal/],
]){
  test(name,()=>{
    const r=mutated(mutation);
    assert.notEqual(r.status,0);
    assert.match(r.stderr,reason);
  });
}
