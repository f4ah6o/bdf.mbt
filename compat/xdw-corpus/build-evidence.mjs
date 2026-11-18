// Strict freshness identity, not a reproducible-build or security attestation.
import fs from 'node:fs';import path from 'node:path';import {spawnSync} from 'node:child_process';import {createHash} from 'node:crypto';import {fileURLToPath} from 'node:url';
const root=fileURLToPath(new URL('../../',import.meta.url));
const digest=b=>createHash('sha256').update(b).digest('hex');
function command(name,args){const p=spawnSync(name,args,{cwd:root,encoding:'utf8',timeout:10000,maxBuffer:8*1024*1024});if(p.error||p.status!==0)throw Error(`cannot identify ${name}`);return p.stdout.trim();}
function inventory(dir,filter,exclude=[]){
  if(!fs.existsSync(dir))throw Error(`build dependency missing: ${dir}`);
  const files=[];const visited=new Set();
  function visit(at,relative){const real=fs.realpathSync(at);const stat=fs.statSync(real);if(stat.isDirectory()){if(visited.has(real))return;visited.add(real);for(const n of fs.readdirSync(real).sort()){if(['.git','_build','target','.bin'].includes(n)||exclude.includes(relative?`${relative}/${n}`:n))continue;visit(path.join(real,n),relative?`${relative}/${n}`:n);}}else if(stat.isFile()&&filter(relative))files.push([relative,digest(fs.readFileSync(real))]);}
  visit(dir,'');return {count:files.length,sha256:digest(JSON.stringify(files))};
}
export function environmentEvidence(){
  const commit=command('git',['rev-parse','HEAD']);
  const tracked=command('git',['ls-files','-z']).split('\0').filter(n=>n.endsWith('.mbt')||n.endsWith('moon.pkg')||['moon.mod','moon.lock','package-lock.json','package.json'].includes(n)).sort();
  const sources=tracked.map(n=>[n,digest(fs.readFileSync(path.join(root,n)))]);
  const core=process.env.MOON_CORE_OVERRIDE??path.join(process.env.MOON_HOME??path.join(process.env.HOME,'.moon'),'lib/core');
  const source=n=>n.endsWith('.mbt')||n.endsWith('moon.pkg')||/moon\.(mod|lock|pkg\.json|mod\.json)$/.test(n);
  const tools={};for(const name of ['moon','moonc']){const file=fs.realpathSync(command('which',[name]));tools[name]={path:file,sha256:digest(fs.readFileSync(file)),version:command(name,[name==='moonc'?'-v':'--version'])};}
  return {commit,trackedSources:{count:sources.length,sha256:digest(JSON.stringify(sources))},allLocalMoonSources:inventory(root,source,['_scratch','node_modules','.mooncakes','compat/xdw-corpus/generated']),dependencies:inventory(path.join(root,'.mooncakes'),source),core:{path:fs.realpathSync(core),...inventory(core,source)},tools,node:{version:process.version,executableSha256:digest(fs.readFileSync(process.execPath))},npmRuntime:inventory(path.join(root,'node_modules'),n=>/\.(js|mjs|cjs|json|wasm|node)$/.test(n)),adapterSha256:digest(JSON.stringify(['candidate.mjs','text-layout.mjs'].map(n=>[n,digest(fs.readFileSync(new URL(n,import.meta.url)))])))};
}

export function assertFresh(saved,current){if(JSON.stringify(saved)!==JSON.stringify(current))throw Error("candidate build environment/source/HEAD changed; rebuild required");}
