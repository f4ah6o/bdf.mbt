import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {comparableMemory} from './memory.mjs';
const data=JSON.parse(readFileSync(process.argv[2],'utf8'));
assert.equal(data.schema,1);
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
for(const [file,input] of Object.entries(inputs)){
  const time=rows.filter(r=>r.kind==='time'&&r.file===file);
  const mem=rows.filter(r=>r.kind==='memory'&&r.file===file);
  assert.equal(time.length,10);
  const row={input,qualifications:{},timing:{},memory:{}};
  const ink=time.filter(r=>r.round===0);
  assert.deepEqual(ink[0].ink,ink[1].ink);
  assert.ok(ink.every(row=>row.rejectedCorrupt===true));
  for(const side of ['go','moon']){
    const r=time.filter(x=>x.side===side).sort((a,b)=>a.round-b.round);
    assert.deepEqual(r.map(x=>x.round),[0,1,2,3,4]);
    assert.ok(r.every(x=>x.warmMs.length===5), 'unexpected number of warm runs');
    for(const x of r)assert.deepEqual(x.checked,r[0].checked);
    row.qualifications[side]={...r[0].checked,inkCounts:r[0].ink};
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
