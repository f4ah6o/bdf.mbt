// Apple Silicon powermetrics harness. Never run implicitly from bench:site.
import { spawn, spawnSync } from 'node:child_process';
import { mkdtemp, readFile, mkdir, rm, writeFile, readdir, rename } from 'node:fs/promises';
import { tmpdir, cpus, release, arch } from 'node:os';
import { basename, join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { performance } from 'node:perf_hooks';
import { expectations, verifyReadback } from './benchmark-contract.mjs';
import { sha256 } from './benchmark-process.mjs';
import { stageProcessInputs } from './benchmark-inputs.mjs';
import { SOC_DOMAINS } from './benchmark-power-policy.mjs';

export function sampledEnergy(log) {
  const headers=[...log.matchAll(/^\*\*\* Sampled system activity .*?\(([\d.]+)ms elapsed\) \*\*\*/gm)];
  if (!headers.length) throw Error('powermetrics sample durations missing');
  let joules=0,seconds=0,fields;
  for (let i=0;i<headers.length;i++) {
    const duration=Number(headers[i][1])/1000, body=log.slice(headers[i].index+headers[i][0].length,headers[i+1]?.index ?? log.length);
    const powers=[...body.matchAll(/^\s*(Combined Power(?:\s*\([^)]*\))?|CPU Power|GPU Power|ANE Power):\s*([\d,.]+)\s*(mW|W)\b/gim)];
    const parse=m=>Number(m[2].replaceAll(',',''))/(m[3].toLowerCase()==='mw'?1000:1);
    // "Combined Power" without a documented domain contract cannot establish
    // a complete SoC estimate. Require one explicit reading for each domain.
    const selected=powers.filter(m=>/^(CPU|GPU|ANE) Power$/i.test(m[1]));
    const domainNames=selected.map(m=>m[1].split(' ')[0].toLowerCase()).sort();
    if (!(duration>0) || domainNames.join('+') !== SOC_DOMAINS || selected.some(m=>!Number.isFinite(parse(m)))) throw Error('complete CPU, GPU and ANE power domains required');
    const selectedFields=domainNames.join('+');
    if (fields && fields !== selectedFields) throw Error('inconsistent power fields'); fields=selectedFields;
    joules += selected.reduce((a,m)=>a+parse(m),0)*duration; seconds += duration;
  }
  return {joules,seconds,count:headers.length,fields};
}
export function energyPerDocument(idle,work,completed) {
  if (!Number.isInteger(completed) || completed<1 || idle.fields!==SOC_DOMAINS || work.fields!==SOC_DOMAINS || idle.count!==work.count || idle.count<2 || ![idle.seconds,work.seconds,idle.joules,work.joules].every(Number.isFinite) || idle.seconds<=0 || work.seconds<=0 || Math.abs(idle.seconds-work.seconds)>Math.max(idle.seconds,work.seconds)*0.05) throw Error('incomplete domains, zero completions or asymmetric sampling');
  const energy=(work.joules-idle.joules/idle.seconds*work.seconds)/completed;
  if (!Number.isFinite(energy) || energy<=0) throw Error('nonpositive or invalid estimated energy');
  return energy;
}
const delay=ms=>new Promise(r=>setTimeout(r,ms));
const run=(file,args,options={})=>new Promise((done,fail)=>{const child=spawn(file,args,{...options,stdio:['ignore','pipe','pipe']});let stderr='';child.stdout.resume();child.stderr.on('data',x=>stderr+=x);child.on('error',fail);child.on('close',code=>code===0?done():fail(Error(`${file} exit ${code}: ${stderr.slice(-500)}`)));});
function command(name) { const r=spawnSync('/usr/bin/which',[name],{encoding:'utf8'}); if(r.status!==0)throw Error(`${name} is unavailable`);return r.stdout.trim(); }
const headerPattern = /^\*\*\* Sampled system activity \(([^\n]*?)\) \(([\d.]+)ms elapsed\) \*\*\*/gm;
export function sampleHeaders(log) {
  const headers=[...log.matchAll(headerPattern)].map(m=>({index:m.index,time:Date.parse(m[1]),duration:Number(m[2])}));
  if (!headers.length || headers.some(h=>!Number.isFinite(h.time) || !(h.duration>0))) throw Error('sampler timestamps unavailable');
  return headers;
}
// The interval bounds passed here must be independently established as
// guaranteed coverage, after accounting for every timestamp and duration error.
// No tolerance may bridge an uncovered portion of the work interval.
export function assertContinuousCoverage(intervals, start, end) {
  if (!Number.isFinite(start) || !Number.isFinite(end) || end<=start || !Array.isArray(intervals)) throw Error('invalid workload interval');
  if (intervals.some(x=>!Number.isFinite(x.start) || !Number.isFinite(x.end) || x.end<=x.start)) throw Error('invalid guaranteed sample interval');
  const ordered=[...intervals].sort((a,b)=>a.start-b.start); let covered=start;
  for (const interval of ordered) {
    if (interval.end<=covered) continue;
    if (interval.start>covered) throw Error('gap in guaranteed sampling coverage');
    covered=interval.end;
    if (covered>=end) return;
  }
  throw Error('insufficient guaranteed sampling coverage');
}
export function assertWorkCoverage(log, start, end) {
  if (!Number.isFinite(start) || !Number.isFinite(end) || end<=start) throw Error('invalid workload interval');
  sampleHeaders(log); // Reject malformed or absent timestamps too.
  // Text headers expose rounded timestamps and elapsed durations, not proven
  // start/end bounds or continuity. They cannot be promoted to exact intervals.
  throw Error('unsupported powermetrics text timestamps: precision and interval boundaries cannot prove continuous workload coverage');
}
// A second header proves the first sample is complete. Its data must parse
// before work begins; startup, partial output, timeout and early exit fail closed.
export function createSamplerReader(stream, timeoutMs=30000) {
  let log='', settled=false, resolveReady, rejectReady;
  const ready=new Promise((ok,fail)=>{resolveReady=ok;rejectReady=fail;});
  const timer=setTimeout(()=>{ if (!settled) {settled=true;rejectReady(Error('sampler readiness timeout'));} },timeoutMs);
  stream.on('data',chunk=>{
    log+=chunk.toString(); if(settled)return;
    const headers=[...log.matchAll(headerPattern)];
    if(headers.length<2)return;
    try { const first=log.slice(headers[0].index,headers[1].index); sampledEnergy(first); sampleHeaders(first); settled=true;clearTimeout(timer);resolveReady(); }
    catch(error) { settled=true;clearTimeout(timer);rejectReady(error); }
  });
  return {ready, log:()=>log, cancel:()=>{clearTimeout(timer);if(!settled){settled=true;rejectReady(Error('sampler exited before readiness'));}}};
}
export async function performProcessWork({workflow, bin, root, inputs, dirs, deadline, runCommand=run, now=()=>performance.now()}) {
  let i=0;
  while(now()<deadline || i%inputs.length!==0) {
    if(i>=dirs.length)throw Error('power output capacity exceeded');
    const x=inputs[i%inputs.length], dir=dirs[i]; i++;
    const out=join(dir,workflow==='libreoffice'?basename(x.name).replace(/\.[^.]+$/,'.pdf'):'out.bdf');
    const argv=workflow==='libreoffice'?['-env:UserInstallation=file://'+join(dir,'profile'),'--headless','--convert-to','pdf','--outdir',dir,x.path]:workflow==='bdf'?['generate',x.path,out]:['convert',x.path,out];
    await runCommand(bin,argv,{cwd:root});
  }
  return i;
}
export async function verifyPowerOutputs({count, workflow, inputs, dirs}, searchText, read=readFile) {
  if(workflow==='libreoffice')throw Error('LibreOffice PDF readback unavailable');
  for (let i=0;i<count;i++) {
    const x=inputs[i%inputs.length];
    const path=join(dirs[i],workflow==='libreoffice'?basename(x.name).replace(/\.[^.]+$/,'.pdf'):'out.bdf');
    const bytes=await read(path);
    if(!bytes.length)throw Error('empty output');
    if(workflow!=='libreoffice')verifyReadback(JSON.parse(searchText(bytes.toString('base64'))),expectations[x.name]);
  }
}

export function assertClockStable(wallStart, wallEnd, monoStart, monoEnd) {
  if (Math.abs((wallEnd-wallStart)-(monoEnd-monoStart))>250) throw Error('clock changed during sampling');
}
export function validatePowerWorkflows(workflows) {
  const allowed=['libreoffice','bdf','bdfmbt-js','bdfmbt-wasm','bdfmbt-native'];
  if(!workflows.length || workflows.some(x=>!allowed.includes(x)) || new Set(workflows).size!==workflows.length) throw Error('invalid or duplicate workflow');
  if(workflows.includes('libreoffice')) throw Error('LibreOffice power is unavailable: PDF readback and fixture-specific page expectations are not configured');
  if(workflows.some(x=>x==='bdfmbt-js'||x==='bdfmbt-wasm')) throw Error('browser power is unavailable: validating every sampled output without retention or encoding overhead is not implemented');
  throw Error('power measurement unavailable: powermetrics text timestamps do not prove continuous sample coverage');
}
async function phase(seconds, action) {
  const auth=spawnSync('/usr/bin/sudo',['-n','-v'],{encoding:'utf8'}); if(auth.status!==0)throw Error('sudo timestamp unavailable: run sudo -v in the terminal before starting');
  const phaseWallStart=Date.now(), phaseMonoStart=performance.now();
  const count=seconds+12, sampler=spawn('/usr/bin/sudo',['-n','/usr/bin/powermetrics','-s','cpu_power,gpu_power,ane_power','-i','1000','-n',String(count),'-f','text','-b','1','-a','0'],{stdio:['ignore','pipe','pipe']});
  let err='',exited=false; sampler.stderr.on('data',x=>err+=x);
  const reader=createSamplerReader(sampler.stdout);
  const finished=new Promise((ok,fail)=>{sampler.on('error',fail);sampler.on('close',code=>{exited=true;code===0?ok():fail(Error(`powermetrics exit ${code}: ${err.slice(-500)}`));});});
  finished.catch(()=>{}); reader.ready.catch(()=>{});
  try {
    await Promise.race([reader.ready,finished.then(()=>{throw Error('sampler exited before readiness');})]);
    // Make the pre-work margin independent of startup latency and buffering.
    await delay(2500); if(exited)throw Error('sampler exited before workload');
    const start=Date.now(), mono=performance.now();
    const outputs=action?await action(mono+seconds*1000):(await delay(seconds*1000), 0);
    const end=Date.now(), monoEnd=performance.now();
    assertClockStable(start,end,mono,monoEnd);
    if(exited)throw Error('work overran sampler');
    await finished;
    assertClockStable(phaseWallStart,Date.now(),phaseMonoStart,performance.now());
    const log=reader.log(), sample=sampledEnergy(log);
    if(sample.count!==count)throw Error('unexpected power sample count');
    assertWorkCoverage(log,start,end);
    return {sample,outputs};
  } catch(e){if(!exited)sampler.kill('SIGINT');await finished.catch(()=>{});throw e;}
  finally {reader.cancel();}
}
export async function probeRapl(dir = '/sys/class/powercap') {
  try { for (const name of await readdir(dir)) { if (!name.startsWith('intel-rapl:')) continue; const raw=await readFile(join(dir,name,'energy_uj'),'utf8'); if (/^\d+$/.test(raw.trim())) return true; } } catch { /* unavailable or not readable */ }
  return false;
}
export async function main(args=process.argv.slice(2)) {
  if (process.platform === 'linux') {
    const readable = await probeRapl();
    throw Error((readable ? 'RAPL is readable but this harness does not yet support Linux sampling.' : 'RAPL energy_uj is unavailable or unreadable.') + ' On a Mac use AC power, run sudo -v, then npm run bench:power -- --workflow WORKFLOW.');
  }
  if (process.platform !== 'darwin') throw Error('Power measurement requires macOS powermetrics.');
  const value=(flag,fallback)=>{const i=args.indexOf(flag);return i<0?fallback:args[i+1];};
  const workflows=args.flatMap((arg,i)=>arg==='--workflow'?[args[i+1]]:[]), rounds=Number(value('--rounds','3')), workSeconds=Number(value('--work-seconds','60'));
  validatePowerWorkflows(workflows);
  if(!Number.isInteger(rounds)||rounds<1||!Number.isInteger(workSeconds)||workSeconds<3)throw Error('usage: --workflow libreoffice|bdf|bdfmbt-js|bdfmbt-wasm|bdfmbt-native [--rounds N] [--work-seconds N] [--bdf-bin PATH]');
  const power=spawnSync('/usr/bin/pmset',['-g','ps'],{encoding:'utf8'});if(power.status!==0||!power.stdout.includes('AC Power'))throw Error('AC power is required');
  const root=resolve(import.meta.dirname,'..'), temp=await mkdtemp(join(tmpdir(),'bdfpower-'));let staged;
  try {
    const names=['basic.docx','basic.pptx','basic.xlsx'], inputs=[]; for(const name of names){const path=join(root,'site/samples',name),bytes=await readFile(path);inputs.push({name,path,bytes,sha256:sha256(bytes)});}
    const upstream=JSON.parse(await readFile(join(root,'site/benchmarks/upstream.json'),'utf8'));for(const x of inputs)if(upstream.process.inputs.find(y=>y.name===x.name)?.sha256!==x.sha256)throw Error('input hash mismatch: '+x.name);
    const {bdf_wasm_search_text}=await import(join(root,'_build/pages/export.js'));
    staged=await stageProcessInputs(new Map(inputs.map(x=>[x.name,{bytes:x.bytes,sha256:x.sha256}])));
    for (const input of inputs) input.path=staged.paths.get(input.name).path;
    const pairs=[], binaries={};
    for (const workflow of workflows) {
    let bin;if(workflow==='libreoffice')bin=command('soffice');else if(workflow==='bdf')bin=value('--bdf-bin') ? resolve(value('--bdf-bin')) : command('bdf');else if(workflow==='bdfmbt-native')bin=join(root,'_build/native/release/build/cmd/bdfbench/bdfbench.exe');
    binaries[workflow]=sha256(await readFile(bin));
    for(let round=0;round<rounds;round++) {
      // Directories are allocated before sampling; converters write their normal
      // output files. No output bytes are read, encoded or retained in work.
      const dirs=[]; for(let i=0;i<1000;i++){const dir=join(temp,`${workflow}-${round}-${i}`);await mkdir(dir);dirs.push(dir);}
      const idle=await phase(workSeconds);
      const action=deadline=>performProcessWork({workflow,bin,root,inputs,dirs,deadline});
      const work=await phase(workSeconds,action);
      // Read and verify all outputs only after the sampler has stopped.
      await verifyPowerOutputs({count:work.outputs,workflow,inputs,dirs},bdf_wasm_search_text);
      for (const x of inputs) if (sha256(await readFile(x.path)) !== x.sha256) throw Error('power input hash changed: '+x.name);
      pairs.push({workflow,round:round+1,documents:work.outputs,idle:idle.sample,work:work.sample,estimated_soc_j_per_document:energyPerDocument(idle.sample,work.sample,work.outputs)});
    }
    }
    const payload={schemaVersion:1,measuredAt:new Date().toISOString(),environment:{description:`${cpus()[0]?.model}, ${process.platform} ${release()} ${arch()}`,node:process.version,binarySha256:binaries},methodology:{workSeconds,rounds,outputVerification:'fixture-readback-v3',scope:'conversion only, no thumbnail; output readback outside sampled phase',inputs:inputs.map(({name,sha256})=>({name,sha256}))},pairs};
    const dest=join(root,'site/benchmarks/bdfmbt-power.json'), tempOutput=dest+'.'+process.pid+'.tmp';
    try { await writeFile(tempOutput,JSON.stringify(payload,null,2)+'\n'); await rename(tempOutput,dest); } finally { await rm(tempOutput,{force:true}); }
  } finally {if(staged)await staged.close();await rm(temp,{recursive:true,force:true});}
}
if(process.argv[1] && import.meta.url===pathToFileURL(resolve(process.argv[1])).href)main().catch(e=>{console.error(e.message);process.exitCode=1;});
