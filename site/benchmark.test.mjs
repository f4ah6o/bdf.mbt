import test from 'node:test';
import assert from 'node:assert/strict';
import { parseTime, verifyProcessExit, verifyProcessInput, verifyPdfReadback, prepareProcessRound, assertFreshOutput } from './benchmark-process.mjs';
import { expectations, verifyReadback, wasmBytes, nonemptyBytes, collectSamples } from './benchmark-contract.mjs';
import { benchmarkSection } from './home.mjs';
import { sampledEnergy, energyPerDocument, probeRapl, createSamplerReader, assertWorkCoverage, assertContinuousCoverage, assertClockStable, validatePowerWorkflows, performProcessWork, verifyPowerOutputs } from './benchmark-power.mjs';
import { POWER_PROOF, SOC_DOMAINS } from './benchmark-power-policy.mjs';
import { snapshotInputs, stageProcessInputs, verifyBrowserHashes } from './benchmark-inputs.mjs';
import { PassThrough } from 'node:stream';
import { fixtures } from './benchmark-fixtures.mjs';
import { createHash } from 'node:crypto';
import { mkdtemp, mkdir, writeFile, readFile, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

test('BSD and GNU time units and malformed output', () => {
  assert.deepEqual(parseTime('  1.25 real  0.31 user  0.20 sys\n  4096 maximum resident set size\n  2048 peak memory footprint\n','darwin'),{elapsed_seconds:1.25,cpu_seconds:0.51,max_rss_bytes:4096,peak_footprint_bytes:2048});
  assert.deepEqual(parseTime('\tUser time (seconds): 1.50\n\tSystem time (seconds): 0.25\n\tElapsed (wall clock) time (h:mm:ss or m:ss): 1:02.50\n\tMaximum resident set size (kbytes): 123\n','linux'),{elapsed_seconds:62.5,cpu_seconds:1.75,max_rss_bytes:125952});
  assert.throws(()=>parseTime('0 real 0 user 0 sys','darwin'));
  assert.throws(()=>parseTime('Maximum resident set size (kbytes): 1','linux'));
  assert.throws(()=>parseTime('  1..2 real 0 user 0 sys\n  10 maximum resident set size','darwin'));
});
test('partial, malformed and missing-content BDF readback is rejected',()=>{
  const result = views=>({ok:true,text:JSON.stringify({views})});
  const slides=Array.from({length:100},(_,i)=>({text:`Slide ${i+1}`}));
  assert.equal(verifyReadback(result([{pages:slides}]),expectations['many-slides.pptx']).pages,100);
  assert.throws(()=>verifyReadback(result([{pages:slides.slice(0,1)}]),expectations['many-slides.pptx']));
  slides[0]={text:'Slide 10'}; assert.throws(()=>verifyReadback(result([{pages:slides}]),expectations['many-slides.pptx'])); slides[0]={text:'Slide 1'};
  slides[49]={text:''}; assert.throws(()=>verifyReadback(result([{pages:slides}]),expectations['many-slides.pptx']));
  assert.throws(()=>verifyReadback({ok:false},expectations['basic.docx']));
  assert.throws(()=>verifyReadback({ok:true,text:'{'},expectations['basic.docx']));
});
test('each spreadsheet view must contain its own expected content',()=>{
  const result = views => ({ok:true,text:JSON.stringify({views})});
  const sheets=expectations['many-sheets.xlsx'].sheets;
  const views=sheets.map(s=>({id:s.id,kind:'sheet',title:s.title,pages:[{text:s.contains.join('\n')}]}));
  assert.equal(verifyReadback(result(views),expectations['many-sheets.xlsx']).views,4);
  const union=views.flatMap(v=>v.pages.map(p=>p.text)).join('\n');
  assert.throws(()=>verifyReadback(result(views.map((v,i)=>({...v,pages:[{text:i===0?union:''}]}))),expectations['many-sheets.xlsx']),/sheet Sheet2/);
  assert.throws(()=>verifyReadback(result(views.map((v,i)=>i===1?{...v,title:'Sheet1'}:v)),expectations['many-sheets.xlsx']));
  assert.throws(()=>verifyReadback(result(views.map((v,i)=>i===1?{...v,id:'sheet1'}:v)),expectations['many-sheets.xlsx']),/sheet/);
  assert.throws(()=>verifyReadback(result(views.map((v,i)=>i===1?{...v,kind:'print'}:v)),expectations['many-sheets.xlsx']),/sheet/);
  assert.throws(()=>verifyReadback(result(views.map((v,i)=>i===2?{...v,pages:[{text:'Sheet3 Row1'}]}:v)),expectations['many-sheets.xlsx']),/Row3000/);
  const basic=expectations['basic.xlsx'];
  assert.throws(()=>verifyReadback(result([{id:'sheet1',kind:'sheet',title:'Sales',pages:[{text:'Quarterly sales row 301'}]},{id:'sheet3',kind:'sheet',title:'Big',pages:[{text:''}]}]),basic),/sheet Big/);
});
test('failed, empty and incomplete outputs never enter a median; verification follows clock',async()=>{
  assert.throws(()=>wasmBytes({ok:false,bdf:'eA=='})); assert.throws(()=>wasmBytes({ok:true,bdf:''})); assert.throws(()=>nonemptyBytes(new Uint8Array()));
  const events=[]; let n=0;
  const r=await collectSamples({warmup:0,iterations:4,now:()=>{events.push('clock');return events.length;},convert:async()=>{n++;if(n===1) throw Error('reject');return n;},verify:async v=>{events.push('verify');if(v===2)throw Error('partial');}});
  assert.equal(r.value,null); assert.equal(r.failures.length,2); assert.deepEqual(events.slice(1,5),['clock','clock','verify','clock']);
});
test('synthetic fixtures are deterministic and distinct',()=>{ const a=fixtures(),b=fixtures(); for(const k of Object.keys(a)) assert.equal(createHash('sha256').update(a[k]).digest('hex'),createHash('sha256').update(b[k]).digest('hex')); });
test('rendering matrix keeps upstream, process, browser and power separate',()=>{
  const upstream={process:{results:{'basic.docx':{libreoffice:{elapsed_seconds:2,max_rss_bytes:100},bdf:{elapsed_seconds:1,max_rss_bytes:50}}}}};
  for(let mask=0;mask<8;mask++) {
    const process=!!(mask&1),browser=!!(mask&2),power=!!(mask&4);
    const ours={methodology:{outputVerification:'fixture-readback-v3'},office:[{input:'basic.docx',...(process?{sha256:'abc',process:{libreoffice:{elapsed_seconds:2,cpu_seconds:1,max_rss_bytes:100},bdfmbt:{elapsed_seconds:1,cpu_seconds:.5,max_rss_bytes:50}}}:{}),...(browser?{js:{ms:12}}:{})}],...(process?{process:{environment:{cpu:'test'},methodology:{outputVerification:'fixture-readback-v3'}}}:{})};
    const sample={fields:SOC_DOMAINS,count:3,seconds:3,joules:3};
    const html=benchmarkSection(upstream,ours,power?{methodology:{outputVerification:'fixture-readback-v3',powerVerification:POWER_PROOF},pairs:[{workflow:'bdfmbt-native',documents:3,estimated_soc_j_per_document:2,idle:sample,work:{...sample,joules:9}}]}:null);
    assert.match(html,/上流公開値：変換＋サムネイル/); assert.match(html,/LibreOffice \+ Poppler/); assert.match(html,/benchmark-measure office/); if(browser) assert.match(html,/benchmark-measure bdfmbt/);
    assert.equal(html.includes('同一環境：経過時間'),process); assert.equal(html.includes('同一環境：CPU 時間'),process); assert.equal(html.includes('ブラウザ内の変換時間'),browser); assert.equal(html.includes('この環境：推定 SoC エネルギー'),power);
    const first=html.slice(html.indexOf('上流公開値：変換＋サムネイル'),html.indexOf('</figure>')); assert.doesNotMatch(first,/bdf\.mbt/);
  }
  assert.match(benchmarkSection(upstream,null,null),/上流公開値/);
  assert.doesNotMatch(benchmarkSection(upstream,{office:[{input:'basic.docx',js:{ms:1}}]},null),/ブラウザ内の変換時間/);
  assert.doesNotMatch(benchmarkSection(upstream,{methodology:{outputVerification:'fixture-readback-v1'},office:[{input:'basic.docx',js:{ms:1}}]},null),/ブラウザ内の変換時間/);
  const legacy={process:{methodology:{outputVerification:'fixture-readback-v1'}},office:[{input:'basic.docx',process:{bdfmbt:{elapsed_seconds:1}}}]};
  assert.doesNotMatch(benchmarkSection(upstream,{methodology:{outputVerification:'fixture-readback-v2'},office:[{input:'basic.docx',js:{ms:1}}]},null),/ブラウザ内の変換時間/);
  const oldPower={methodology:{outputVerification:'fixture-readback-v1'},pairs:[{workflow:'bdfmbt-native',estimated_soc_j_per_document:1}]};
  const oldHtml=benchmarkSection(upstream,legacy,oldPower); assert.doesNotMatch(oldHtml,/同一環境：経過時間/);assert.doesNotMatch(oldHtml,/この環境：推定 SoC エネルギー/);
  legacy.process.methodology.outputVerification='fixture-readback-v2'; oldPower.methodology.outputVerification='fixture-readback-v2';
  const v2Html=benchmarkSection(upstream,legacy,oldPower); assert.doesNotMatch(v2Html,/同一環境：経過時間|この環境：推定 SoC エネルギー/);
});

test('process exit and output are both required',()=>{
  assert.throws(()=>verifyProcessExit({status:1},Buffer.from('x'))); assert.throws(()=>verifyProcessExit({status:0},Buffer.alloc(0))); assert.doesNotThrow(()=>verifyProcessExit({status:0},Buffer.from('x')));
});
test('power samples are integrated and failures cannot yield energy',()=>{
  const log=w=>`*** Sampled system activity (1000ms elapsed) ***\nCPU Power: ${w} mW\nGPU Power: 100 mW\nANE Power: 0 mW\n*** Sampled system activity (1000ms elapsed) ***\nCPU Power: ${w} mW\nGPU Power: 100 mW\nANE Power: 0 mW\n`;
  const idle=sampledEnergy(log(900)), work=sampledEnergy(log(1900));
  assert.equal(energyPerDocument(idle,work,2),1);
  assert.throws(()=>energyPerDocument(idle,work,0)); assert.throws(()=>energyPerDocument(idle,{...work,count:1},2)); assert.throws(()=>energyPerDocument(idle,{...work,fields:'combined'},2)); assert.throws(()=>energyPerDocument(idle,{...work,seconds:4},2));
  assert.throws(()=>sampledEnergy('sampler failed')); assert.throws(()=>sampledEnergy('*** Sampled system activity (1000ms elapsed) ***\nGPU Power: 5 mW'));
});

test('RAPL probe distinguishes missing and readable counters',async()=>{
  const dir=await mkdtemp(join(tmpdir(),'bdf-rapl-test-')); try { assert.equal(await probeRapl(dir),false); await mkdir(join(dir,'intel-rapl:0')); await writeFile(join(dir,'intel-rapl:0','energy_uj'),'1234\n'); assert.equal(await probeRapl(dir),true); } finally { await rm(dir,{recursive:true,force:true}); }
});

test('sampler readiness and continuous coverage fail closed',async()=>{
  const stream=new PassThrough(), reader=createSamplerReader(stream,1000); let ready=false;
  reader.ready.then(()=>ready=true);
  const t=Date.parse('2026-11-18T09:00:00Z');
  const sample=i=>`*** Sampled system activity (${new Date(t+i*1000).toUTCString()}) (1000ms elapsed) ***\nCPU Power: 1000 mW\nGPU Power: 100 mW\nANE Power: 0 mW\n`;
  stream.write('startup delayed\n'); await Promise.resolve(); assert.equal(ready,false);
  stream.write(sample(0)); await Promise.resolve(); assert.equal(ready,false);
  stream.write(sample(1)); await reader.ready; assert.equal(ready,true); reader.cancel();
  const log=Array.from({length:20},(_,i)=>sample(i)).join('');
  // Even apparently consecutive one-second headers are too coarse to prove
  // whether adjacent intervals overlap; never silently round away the gap.
  assert.throws(()=>assertWorkCoverage(log,t+5000,t+15000),/precision/);
  const missing=Array.from({length:20},(_,i)=>sample(i<8?i:i+1)).join('');
  assert.throws(()=>assertWorkCoverage(missing,t+7500,t+8500),/precision/);
  assert.doesNotThrow(()=>assertContinuousCoverage([{start:0,end:5},{start:5,end:10}],1,9));
  assert.throws(()=>assertContinuousCoverage([{start:0,end:5},{start:5.000001,end:10}],1,9),/gap/);
  assert.throws(()=>assertContinuousCoverage([{start:0,end:4},{start:6,end:10}],4.5,6.5),/gap/);
  assert.throws(()=>assertContinuousCoverage([{start:2,end:9}],1,9),/gap/);
  assert.throws(()=>assertWorkCoverage('*** Sampled system activity (1000ms elapsed) ***',t,t+1000),/timestamps/);
  assert.doesNotThrow(()=>assertClockStable(1000,3000,0,2000)); assert.throws(()=>assertClockStable(1000,4000,0,2000),/clock changed/);
  const badStream=new PassThrough(), bad=createSamplerReader(badStream,1000);
  badStream.write(sample(0).replace('CPU Power: 1000 mW','no power')+sample(1)); await assert.rejects(bad.ready); bad.cancel();
});
test('process power work retains only a count and reads outputs after the phase',async()=>{
  const events=[], inputs=['basic.docx','basic.pptx','basic.xlsx'].map(name=>({name,path:name}));
  let ticks=0;
  const outputs=await performProcessWork({workflow:'bdfmbt-native',bin:'fake',root:'.',inputs,dirs:['one','two','three'],deadline:1,now:()=>ticks++,runCommand:async()=>events.push('convert')});
  assert.deepEqual(events,['convert','convert','convert']);
  assert.equal(outputs,3); // Only a count crosses the sampled boundary.
  await assert.rejects(verifyPowerOutputs({count:outputs,workflow:'bdfmbt-native',inputs,dirs:['one','two','three']},()=>JSON.stringify({ok:false}),async()=>{events.push('read');return Buffer.from('x');}));
  assert.deepEqual(events,['convert','convert','convert','read']);
  assert.throws(()=>validatePowerWorkflows(['bdfmbt-js']),/unavailable/);
  assert.throws(()=>validatePowerWorkflows(['bdfmbt-native','bdfmbt-wasm']),/unavailable/);
  assert.throws(()=>validatePowerWorkflows(['bdfmbt-native','bdf']),/continuous sample coverage/);
});
test('browser hashes and staged process inputs match the same source snapshot',async()=>{
  const dir=await mkdtemp(join(tmpdir(),'bdf-input-test-')); let staged;
  try {
    const names=['basic.docx','basic.pptx','basic.xlsx']; const upstream={process:{inputs:[]}};
    for(const name of names){const bytes=Buffer.from(name);await writeFile(join(dir,name),bytes);upstream.process.inputs.push({name,sha256:createHash('sha256').update(bytes).digest('hex')});}
    const inputs=await snapshotInputs({samplesDir:dir,upstream,includeSynthetic:false});
    await writeFile(join(dir,names[0]),'changed after build');
    staged=await stageProcessInputs(inputs);
    assert.deepEqual(await readFile(staged.paths.get(names[0]).path),Buffer.from(names[0]));
    await verifyProcessInput(staged.paths.get(names[0]),names[0]);
    await writeFile(staged.paths.get(names[0]).path,'tampered');
    await assert.rejects(verifyProcessInput(staged.paths.get(names[0]),names[0]),/hash changed/);
    const rows=names.map(input=>({input,sha256:inputs.get(input).sha256}));
    assert.doesNotThrow(()=>verifyBrowserHashes(rows,inputs));
    rows[0].sha256=createHash('sha256').update('changed after build').digest('hex');
    assert.throws(()=>verifyBrowserHashes(rows,inputs),/hash mismatch/);
    await assert.rejects(snapshotInputs({samplesDir:dir,upstream,includeSynthetic:false}),/hash mismatch/);
  } finally {if(staged)await staged.close();await rm(dir,{recursive:true,force:true});}
});

test('upstream regenerated large inputs remain separate, unscaled references',()=>{
  const one=(a,b)=>({libreoffice:{elapsed_seconds:a,max_rss_bytes:1048576},bdf:{elapsed_seconds:b,max_rss_bytes:2097152}});
  const upstream={process:{results:{'basic.docx':one(2,1),'many-sheets.xlsx':one(10,2),'many-slides.pptx':one(9,3)}}};
  const html=benchmarkSection(upstream,null,null);
  const cards=[...html.matchAll(/<figure class="benchmark-card">([\s\S]*?)<\/figure>/g)].map(m=>m[1]);
  const refs=cards.filter(x=>x.includes('上流参考値：')); assert.equal(refs.length,4);
  for(const card of refs){assert.doesNotMatch(card,/benchmark-track|倍の速度/);assert.match(card,/未確認/);}
  const shared=cards.filter(x=>x.includes('上流公開値：変換＋サムネイル')||x.includes('上流公開値：最大 RSS')||x.includes('上流公開値の主な結果'));
  for(const card of shared)assert.doesNotMatch(card,/合成 XLSX|合成 PPTX/);
});
test('LibreOffice requires fresh isolated output and page-specific PDF readback',async()=>{
  const dir=await mkdtemp(join(tmpdir(),'bdf-round-test-'));
  try {
    const first=await prepareProcessRound(dir,'libreoffice','basic.pptx');
    const second=await prepareProcessRound(dir,'libreoffice','basic.pptx');
    assert.notEqual(first.profile,second.profile); assert.notEqual(first.outdir,second.outdir); assert.match(first.profileUrl,/^file:/);
    await assertFreshOutput(first.output); await writeFile(first.output,'stale'); await assert.rejects(assertFreshOutput(first.output),/already exists/);
    const expected=[['first page'],['second page']], bytes=Buffer.from('%PDF-1.7 sample');
    await verifyPdfReadback(bytes,expected,async()=>['first page','second page']);
    await assert.rejects(verifyPdfReadback(bytes,null,async()=>['anything']),/unavailable/);
    await assert.rejects(verifyPdfReadback(bytes,expected,undefined),/unavailable/);
    await assert.rejects(verifyPdfReadback(bytes,expected,async()=>['first page']),/incomplete/);
    await assert.rejects(verifyPdfReadback(bytes,expected,async()=>['first page second page','']),/page 2/);
    await assert.rejects(verifyPdfReadback(bytes,expected,async()=>{throw Error('invalid PDF');}),/invalid PDF/);
    assert.throws(()=>validatePowerWorkflows(['libreoffice']),/PDF readback/);
    await assert.rejects(verifyPowerOutputs({count:1,workflow:'libreoffice',inputs:[],dirs:[]},()=>''),/PDF readback/);
  } finally {await rm(dir,{recursive:true,force:true});}
});

test('partial and inconsistent power domains cannot become comparable SoC values',()=>{
  const header='*** Sampled system activity (1000ms elapsed) ***\n';
  const cpu=header+'CPU Power: 1000 mW\n';
  assert.throws(()=>sampledEnergy(cpu),/CPU, GPU and ANE/);
  assert.throws(()=>sampledEnergy(header+'Combined Power: 1000 mW\n'),/CPU, GPU and ANE/);
  assert.throws(()=>sampledEnergy(header+'Combined Power (CPU + GPU + ANE): 1000 mW\n'),/CPU, GPU and ANE/);
  const complete=header+'CPU Power: 1000 mW\nGPU Power: 500 mW\nANE Power: 10 mW\n';
  assert.throws(()=>sampledEnergy(complete+cpu),/CPU, GPU and ANE/);
  const cpuOnly={fields:'cpu',count:2,seconds:2,joules:2};
  assert.throws(()=>energyPerDocument(cpuOnly,{...cpuOnly,joules:4},1),/incomplete domains/);
  const sample={fields:SOC_DOMAINS,count:2,seconds:2,joules:2};
  const pair={workflow:'bdf',documents:2,estimated_soc_j_per_document:1,idle:sample,work:{...sample,joules:4}};
  const data={methodology:{outputVerification:'fixture-readback-v3',powerVerification:POWER_PROOF},pairs:[pair]};
  const upstream={process:{results:{'basic.docx':{libreoffice:{elapsed_seconds:2,max_rss_bytes:10},bdf:{elapsed_seconds:1,max_rss_bytes:5}}}}};
  assert.match(benchmarkSection(upstream,null,data),/この環境：推定 SoC エネルギー/);
  assert.doesNotMatch(benchmarkSection(upstream,null,{...data,methodology:{outputVerification:'fixture-readback-v3'}}),/この環境：推定 SoC エネルギー/);
  const mixed={...data,pairs:[pair,{...pair,workflow:'bdfmbt-native',idle:{...sample,fields:'cpu'},work:{...sample,fields:'cpu'}}]};
  assert.doesNotMatch(benchmarkSection(upstream,null,mixed),/この環境：推定 SoC エネルギー/);
  const mismatched={...data,pairs:[{...pair,work:{...sample,fields:'cpu+gpu'}}]};
  assert.doesNotMatch(benchmarkSection(upstream,null,mismatched),/この環境：推定 SoC エネルギー/);
  const upstreamPower={...upstream,power:{median_estimated_soc_j_per_document:{libreoffice:7,bdf:1},pairs:[{workflow:'libreoffice',estimated_soc_j_per_document:7},{workflow:'bdf',estimated_soc_j_per_document:1}]}};
  const references=benchmarkSection(upstreamPower,null,null);
  const cards=[...references.matchAll(/<figure class="benchmark-card">([\s\S]*?)<\/figure>/g)].map(m=>m[1]).filter(card=>card.includes('エネルギー参考値'));
  assert.equal(cards.length,2); for(const card of cards){assert.doesNotMatch(card,/benchmark-track|SoC|倍の速度/);assert.match(card,/未記録/);}
  assert.match(cards.join(' '),/7\.00 J/);assert.match(cards.join(' '),/1\.00 J/);
});


test('upstream energy uses published median and roundtrip JS is not labelled Worker',()=>{
  const data={process:{results:{},created_utc:'2026-11-18'},power:{pairs:[1,2,9].map(value=>({workflow:'libreoffice',estimated_soc_j_per_document:value})),median_estimated_soc_j_per_document:{libreoffice:2}}};
  const html=benchmarkSection(data,{roundtrip:[{label:'PDF',js:3,wasm:2}]},null);
  assert.match(html,/2\.00 J \/ 文書/);
  assert.doesNotMatch(html,/4\.00 J \/ 文書/);
  assert.match(html,/上流公表の中央値/);
  assert.doesNotMatch(html,/JS（Worker）/);
});
