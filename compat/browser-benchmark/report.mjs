import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {comparableMemory} from './memory.mjs';
import {tierCases, requireImageGeometry} from './tiers.mjs';
import {createHash} from 'node:crypto';
const data=JSON.parse(readFileSync(process.argv[2],'utf8'));
assert.ok([1,2].includes(data.schema));
const tiered=data.schema===2;
if(tiered)assert.deepEqual(data.profile,{timingRounds:3,warmSamples:3,repeats:3});
const fixtures=tiered?tierCases(data.tier):null;
const rounds=tiered?data.profile.timingRounds:5;
const warmCount=tiered?data.profile.warmSamples:5;
const {inputs,assets,rows,environment,source}=data;
const ordered=x=>[...x].sort((a,b)=>a-b);
const stats=x=>{assert.ok(x.length&&x.every(Number.isFinite)); const s=ordered(x),i=s.length>>1;
  return {n:s.length,median:s.length%2?s[i]:(s[i-1]+s[i])/2,min:s[0],max:s.at(-1)};};
const summary={date:data.measuredAt,environment,source,assets:{},cases:{}};
for(const [side,key] of [['go','/go/converter.wasm'],['moon','/moon/wasm-gc.wasm']]){
  const ids=Object.keys(assets).filter(p=>p.startsWith('/'+side+'/')).sort();
  const requests=rows.filter(r=>r.kind==='time'&&r.side===side).map(r=>r.requests);
  for(const received of requests){
    assert.deepEqual(received.map(x=>x.path).sort(),ids);
    for(const r of received) {
      assert.equal(r.status,200, 'cold response must be HTTP 200');
      assert.equal(r.cache,'no-store');
      assert.equal(r.encoding,'br');
      assert.equal(r.encodedBodyBytes,assets[r.path].br);
    }
  }
  summary.assets[side]={wasm:assets[key],coldEncodedBodies:ids.reduce((n,x)=>n+assets[x].br,0),
    assets:ids.map(path=>({path,...assets[path]}))};
}
if(tiered){
  assert.deepEqual(Object.keys(inputs).sort(),Object.keys(fixtures).sort());
  assert.deepEqual(Object.keys(data.admissions).sort(),Object.keys(fixtures).sort());
  assert.ok(rows.every(row=>Object.hasOwn(fixtures,row.file)&&(row.kind==='time'||row.kind==='memory')),'unknown measured arm');
}
function requireQualification(admission,plan) {
  for(const side of ['go','moon']){
    const result=admission.sides[side];
    assert.equal(result.side,side);
    assert.ok(Number.isSafeInteger(result.checked.imagesUsed)&&result.checked.imagesUsed>=plan.embeddedImages,'missing reachable image resources');
    const main=result.checked.views.find(view=>view.id===plan.view);
    assert.equal(main.sizes.length,plan.pages);
    assert.ok(main.sizes.every(([w,h])=>w===plan.width&&h===plan.height));
    for(const mark of plan.matches)
      if(mark.title)assert.ok(main.index.some(([i,t])=>i===mark.i&&t===mark.title),'missing expected title');
  }
  requireImageGeometry(admission.sides,plan);
  assert.deepEqual(admission.sides.go.checked.views,admission.sides.moon.checked.views,'view semantics differ');
  assert.deepEqual(admission.sides.go.checked.warnings,admission.sides.moon.checked.warnings,'warnings differ');
}
for(const [file,input] of Object.entries(inputs)){
  const time=rows.filter(r=>r.kind==='time'&&r.file===file);
  const mem=rows.filter(r=>r.kind==='memory'&&r.file===file);
  const row={input,qualifications:{},timing:{},memory:{}};
  if(tiered){
    const fixture=fixtures[file], admission=data.admissions[file];
    assert.deepEqual(input.plan,fixture.plan);
    assert.equal(input.bytes,fixture.bytes.length);
    assert.equal(input.sha256,createHash('sha256').update(fixture.bytes).digest('hex'));
    assert.equal(typeof admission.admitted,'boolean');
    if(admission.admitted)requireQualification(admission,input.plan);
    if(!admission.admitted||admission.timingFailure||data.qualificationOnly){
      assert.equal(time.length+mem.length,0,'unqualified measurement must not be pooled');
      row.status=admission.admitted?'qualified-not-measured':'not-comparable';
      row.reason=admission.reason??admission.timingFailure??'qualification-only';
      row.qualifications=admission.sides;
      summary.cases[file]=row;
      continue;
    }
  }
  assert.equal(time.length,rounds*2);
  const ink=time.filter(r=>r.round===0);
  assert.ok(ink.every(r=>r.rejectedCorrupt===true));
  if(!tiered)assert.deepEqual(ink[0].ink,ink[1].ink);
  for(const side of ['go','moon']){
    const r=time.filter(x=>x.side===side).sort((a,b)=>a.round-b.round);
    assert.deepEqual(r.map(x=>x.round),Array.from({length:rounds},(_,i)=>i));
    assert.ok(r.every(x=>x.warmMs.length===warmCount), 'unexpected number of warm runs');
    const pin=tiered?data.admissions[file].sides[side]:null;
    for(const x of r)assert.deepEqual(x.checked,pin?.checked??r[0].checked);
    row.qualifications[side]={...r[0].checked,inkCounts:pin?.ink??r[0].ink};
    row.timing[side]={cold:stats(r.map(x=>x.coldMs)),warm:stats(r.flatMap(x=>x.warmMs)),
      // Groups remain visible: the raw five conversions within one warmed browser are not independent cold runs.
      warmArmMedians:stats(r.map(x=>stats(x.warmMs).median))};
  }
  if(comparableMemory(mem)){
    for(const r of mem){
      const peak=Math.max(r.baseline.pssKiB,...r.trace.map(x=>x.pssKiB));
      row.memory[r.side]={n:r.trace.length,baselineKiB:r.baseline.pssKiB,observedPeakKiB:peak,
        retainedKiB:r.retained.pssKiB,peakDeltaKiB:peak-r.baseline.pssKiB,
        retainedDeltaKiB:r.retained.pssKiB-r.baseline.pssKiB};
    }
  }else row.memory={status:'N/A',reason:'missing samples or unequal Chromium process scopes'};
  summary.cases[file]=row;
}
console.log(JSON.stringify(summary,null,2));
