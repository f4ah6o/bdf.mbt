// Exact-output audit. No whitespace, formatting, warning or attachment-content normalization.
import { readFileSync, writeFileSync, readdirSync, mkdirSync, existsSync } from 'node:fs';
import { resolve, relative, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createHash } from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { isDeepStrictEqual } from 'node:util';
const here=dirname(fileURLToPath(import.meta.url));
const root=resolve(here,'../..');
const hash=b=>createHash('sha256').update(b).digest('hex');
export const profiles=['default','keep-running','internal-links','images-none','tables-files','tables-none'];
const fields=['markdown','files','warnings','views','images','tables'];
export function differences(a,b){
 if(!a.ok||!b.ok)return ['error'];
 return fields.filter(k=>!isDeepStrictEqual(a[k],b[k]));
}
function candidate(input,profile){
 return import(resolve(root,'_build/js/debug/build/compat/markdown/export-audit/export-audit.js')).then(m=>JSON.parse(m.audit_markdown(readFileSync(input),profile)));
}
export function canonical(r){
 if(!r || typeof r.ok!=='boolean')throw Error('invalid status');
 if(!r.ok){if(typeof r.error!=='string')throw Error('missing error');return r;}
 if(r.ok){
  if(typeof r.markdown!=='string'||!Array.isArray(r.files)||!Array.isArray(r.warnings)||r.warnings.some(w=>typeof w!=='string'))throw Error('invalid output shape');
  for(const k of ['views','images','tables'])if(!Number.isSafeInteger(r[k])||r[k]<0)throw Error('invalid counter');
  const names=new Set();
  for(const f of r.files){if(typeof f.name!=='string'||typeof f.bytes!=='string'||Buffer.from(f.bytes,'base64').toString('base64')!==f.bytes)throw Error('invalid attachment');if(names.has(f.name))throw Error('duplicate attachment name');names.add(f.name);}
  r.files.sort((a,b)=>a.name<b.name?-1:a.name>b.name?1:0);
 }
 return r;
}
function invoke(command,args){
 const p=spawnSync(command,args,{encoding:'utf8',timeout:15000,maxBuffer:32*1024*1024});
 if(p.error||p.status!==0)return {ok:false,stage:'process',error:String(p.error??p.stderr),exit:p.status,signal:p.signal};
 try{return canonical(JSON.parse(p.stdout));}catch(e){return {ok:false,stage:'output',error:String(e)};}
}
function walk(dir){return readdirSync(dir,{withFileTypes:true}).flatMap(e=>e.isDirectory()?walk(resolve(dir,e.name)):[resolve(dir,e.name)]);}
async function main(){
 const [mode,...args]=process.argv.slice(2);
 if(mode==='--one'){
  if(args.length!==2||!profiles.includes(args[1]))throw Error('invalid single case');
  console.log(JSON.stringify(canonical(await candidate(...args))));return;
 }
 if(mode!=='--run'||args.length!==3)throw Error('usage: export-audit.mjs --run UPSTREAM_ROOT ORACLE_BIN NEW_OUTPUT_DIR');
 const [upstream,oracle,out]=args.map(p=>resolve(p));
 if(existsSync(out))throw Error('output must not exist (no stale or partial reuse)');
 const pin=JSON.parse(readFileSync(resolve(here,'export-audit-upstream.json'),'utf8'));
 for(const [file,expected] of Object.entries({...pin.sources,...pin.fixtures})){
  if(hash(readFileSync(resolve(upstream,file)))!==expected)throw Error(`upstream hash mismatch: ${file}`);
 }
 const actual=walk(resolve(upstream,'testdata')).filter(f=>f.endsWith('.bdf')).map(f=>relative(upstream,f)).sort();
 if(!isDeepStrictEqual(actual,Object.keys(pin.fixtures).sort()))throw Error('fixture inventory mismatch');
 mkdirSync(out,{recursive:true});
 const cases=[];
 for(const file of actual)for(const profile of profiles){
  const input=resolve(upstream,file);
  const reference=invoke(oracle,[input,profile]);
  const candidate=invoke(process.execPath,[fileURLToPath(import.meta.url),'--one',input,profile]);
  const diff=differences(reference,candidate);
  const status=!reference.ok||!candidate.ok ? (reference.ok?'candidate-error':candidate.ok?'upstream-error':'both-error') : diff.length?'different':'exact';
  const id=String(cases.length).padStart(4,'0');
  writeFileSync(resolve(out,`${id}.json`),JSON.stringify({file,profile,reference,candidate},null,2)+'\n',{flag:'wx'});
  cases.push({id,file,profile,status,differences:diff});
 }
 const counts={};for(const c of cases)counts[c.status]=(counts[c.status]??0)+1;
 const summary={upstream:pin.commit,fixture_count:actual.length,profiles,case_count:cases.length,counts,candidate_js_sha256:hash(readFileSync(resolve(root,'_build/js/debug/build/compat/markdown/export-audit/export-audit.js'))),oracle_sha256:hash(readFileSync(oracle)),cases};
 writeFileSync(resolve(out,'summary.json'),JSON.stringify(summary,null,2)+'\n',{flag:'wx'});
 console.log(JSON.stringify({fixtures:actual.length,cases:cases.length,counts}));
}
if(process.argv[1]&&resolve(process.argv[1])===fileURLToPath(import.meta.url))await main();
