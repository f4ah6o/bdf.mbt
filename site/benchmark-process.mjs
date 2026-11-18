// Fresh-process conversion-only measurements; verification happens after time exits.
import { spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { mkdtemp, readFile, rm, stat, mkdir, lstat } from 'node:fs/promises';
import { tmpdir, cpus, release, arch } from 'node:os';
import { basename, join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { expectations, median, verifyReadback } from './benchmark-contract.mjs';

const seconds = value => { if (typeof value !== 'string' || !/^(?:\d+:){0,2}\d+(?:\.\d+)?$/.test(value)) throw Error('invalid elapsed time'); return value.split(':').map(Number).reduce((a,b)=>a*60+b,0); };
export function parseTime(text, platform) {
  let elapsed, user, system, rss, footprint;
  if (platform === 'darwin') {
    const t = text.match(/(?:^|\n)\s*([\d.]+)\s+real\s+([\d.]+)\s+user\s+([\d.]+)\s+sys\b/);
    const r = text.match(/(?:^|\n)\s*(\d+)\s+maximum resident set size\b/);
    const p = text.match(/(?:^|\n)\s*(\d+)\s+peak memory footprint\b/);
    if (!t || !r) throw Error('unrecognized BSD time output');
    [,elapsed,user,system] = t; rss = Number(r[1]); footprint = p ? Number(p[1]) : undefined;
  } else if (platform === 'linux') {
    const get = key => text.match(new RegExp('(?:^|\\n)\\s*'+key+':\\s*([^\\n]+)'))?.[1]?.trim();
    elapsed = get('Elapsed \\(wall clock\\) time \\(h:mm:ss or m:ss\\)'); user = get('User time \\(seconds\\)'); system = get('System time \\(seconds\\)');
    const r = get('Maximum resident set size \\(kbytes\\)');
    if (elapsed == null || user == null || system == null || r == null || !/^\d+$/.test(r)) throw Error('unrecognized GNU time output');
    rss = Number(r)*1024;
  } else throw Error('unsupported time platform');
  if (![user,system].every(v => typeof v === 'string' && /^\d+(?:\.\d+)?$/.test(v))) throw Error('invalid CPU time');
  const result = { elapsed_seconds:seconds(elapsed), cpu_seconds:Number(user)+Number(system), max_rss_bytes:rss };
  if (footprint !== undefined) result.peak_footprint_bytes = footprint;
  if (Object.values(result).some(x=>!Number.isFinite(x) || x < 0) || rss <= 0) throw Error('invalid time output');
  return result;
}
export function verifyProcessExit(result, output) {
  if (result.error || result.status !== 0) throw Error(`process failed: ${result.error?.code ?? result.status}`);
  if (!output?.length) throw Error('empty output');
}
export const sha256 = bytes => createHash('sha256').update(bytes).digest('hex');
const run = (cmd,args,options={}) => spawnSync(cmd,args,{encoding:'utf8',maxBuffer:64*1024*1024,...options});
const which = name => { const x=run('/usr/bin/which',[name]); return x.status===0 ? x.stdout.trim() : null; };
export async function verifyProcessInput(input, name) {
  if (sha256(await readFile(input.path)) !== input.sha256) throw Error('process input hash changed: '+name);
}
// Fixtures need PDF-specific, page-by-page expectations: BDF page counts do
// not describe LibreOffice pagination. No such expectations are available yet.
export async function verifyPdfReadback(bytes, expectedPages, inspect) {
  if (!bytes?.length || !Array.isArray(expectedPages) || !expectedPages.length || typeof inspect !== 'function') throw Error('PDF readback or fixture expectations unavailable');
  if (expectedPages.some(p=>!Array.isArray(p) || !p.length || p.some(t=>typeof t!=='string' || !t))) throw Error('invalid PDF page expectations');
  const pages=await inspect(bytes);
  if (!Array.isArray(pages) || pages.length!==expectedPages.length || pages.some(p=>typeof p!=='string')) throw Error('PDF incomplete or invalid');
  for (let i=0;i<pages.length;i++) for(const text of expectedPages[i]) if(!pages[i].includes(text)) throw Error(`PDF page ${i+1} missing content`);
}
export async function prepareProcessRound(temp, workflow, name) {
  const dir=await mkdtemp(join(temp,'round-')), outdir=join(dir,'output');
  await mkdir(outdir);
  const profile=workflow==='libreoffice'?join(dir,'profile'):null;
  if(profile) await mkdir(profile);
  const output=join(outdir,workflow==='libreoffice'?basename(name).replace(/\.[^.]+$/,'.pdf'):'output.bdf');
  return {dir,outdir,output,profile,profileUrl:profile?pathToFileURL(profile).href:null};
}
export async function assertFreshOutput(path) {
  try { await lstat(path); } catch(error) { if(error.code==='ENOENT') return; throw error; }
  throw Error('output already exists before conversion');
}
export async function measureProcesses({ root, rounds=5, upstreamSrc, searchText, inputs, pdfExpectations={}, pdfReader }) {
  if (!Number.isInteger(rounds) || rounds < 3) throw Error('at least three rounds required');
  const platform = process.platform; if (!['darwin','linux'].includes(platform)) throw Error('unsupported platform');
  const temp = await mkdtemp(join(tmpdir(),'bdfbench-'));
  try {
    const build = run('moon',['build','--target','native','--release','cmd/bdfbench'],{cwd:root});
    if (build.status!==0) throw Error('native build failed: '+build.stderr.slice(-1000));
    const native = join(root,'_build/native/release/build/cmd/bdfbench/bdfbench.exe');
    const workflows = { bdfmbt: native }; const failures = [];
    const soffice = which('soffice'); if (soffice) workflows.libreoffice = soffice; else failures.push({workflow:'libreoffice',error:'soffice unavailable'});
    if (upstreamSrc) {
      const bdf = join(temp,'bdf'); const go = run('go',['build','-mod=readonly','-o',bdf,'./cmd/bdf'],{cwd:upstreamSrc,env:{...process.env,GOCACHE:join(temp,'gocache'),GOPATH:join(temp,'gopath'),GOMODCACHE:join(temp,'gomodcache')}});
      if (go.status===0) workflows.bdf=bdf; else failures.push({workflow:'bdf',error:'upstream build failed (exit '+go.status+')'});
    } else failures.push({workflow:'bdf',error:'upstream source unavailable'});
    if (!(inputs instanceof Map) || inputs.size !== Object.keys(expectations).length) throw Error('missing process input snapshots');
    const office = [];
    for (const name of Object.keys(expectations)) {
      const source = inputs.get(name); if (!source) throw Error('missing process input: '+name);
      const input = source.path, hash = source.sha256;
      const checkInput = () => verifyProcessInput(source, name);
      await checkInput();
      const row = { input:name, sha256:hash, process:{} };
      for (const [workflow,bin] of Object.entries(workflows)) {
        if (workflow==='libreoffice' && (!pdfExpectations[name] || typeof pdfReader !== 'function')) { failures.push({input:name,workflow,error:'PDF readback or fixture expectations unavailable'}); continue; }
        const samples = [];
        for (let i=0;i<rounds;i++) {
          const round=await prepareProcessRound(temp,workflow,name);
          const out=round.output;
          try { await assertFreshOutput(out); } catch (error) { failures.push({input:name,workflow,round:i+1,error:error.message}); continue; }
          const args=workflow==='libreoffice'?['-env:UserInstallation='+round.profileUrl,'--headless','--convert-to','pdf','--outdir',round.outdir,input]:workflow==='bdf'?['generate',input,out]:['convert',input,out];
          await checkInput();
          const result=run('/usr/bin/time',[platform==='darwin'?'-l':'-v',bin,...args],{cwd:root});
          await checkInput();
          try {
            if (result.error || result.status !== 0) verifyProcessExit(result, null);
            const output=await readFile(out); verifyProcessExit(result, output);
            const metrics=parseTime(result.stderr,platform);
            if (workflow==='libreoffice') await verifyPdfReadback(output,pdfExpectations[name],pdfReader);
            else verifyReadback(JSON.parse(searchText(output.toString('base64'))),expectations[name]);
            samples.push(metrics);
          } catch(e) { failures.push({input:name,workflow,round:i+1,error:e.code ? 'output unavailable: '+e.code : e.message}); }
        }
        if (samples.length>=3) row.process[workflow]=Object.fromEntries(Object.keys(samples[0]).map(k=>[k,median(samples.map(x=>x[k]))]));
        else failures.push({input:name,workflow,error:`only ${samples.length} valid samples`});
      }
      office.push(row);
    }
    const binaries={}; for(const [key,path] of Object.entries(workflows)) binaries[key]={sha256:sha256(await readFile(path)),bytes:(await stat(path)).size};
    const versions = {}; for (const [key, cmd, args] of [['moon','moon',['version']], ['go','go',['version']], ['soffice',soffice,['--version']]]) if (cmd) { const v=run(cmd,args); versions[key]=(v.stdout || v.stderr || '').trim().slice(0,500); }
    return { office, failures, measuredAt:new Date().toISOString(), environment:{platform,release:release(),arch:arch(),cpu:cpus()[0]?.model,node:process.version,versions,binaries}, methodology:{rounds,statistic:'median',outputVerification:'fixture-readback-v3',scope:'conversion only; verification outside timing',inputHashes:'basic: upstream published SHA-256; synthetic: generated locally'} };
  } finally { await rm(temp,{recursive:true,force:true}); }
}
