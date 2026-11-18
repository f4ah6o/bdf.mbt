import fs from 'node:fs';
import path from 'node:path';
import {fileURLToPath,pathToFileURL} from 'node:url';
import {spawnSync} from 'node:child_process';
import {sha256,compareChannels} from './compare.mjs';
import {buildCandidate,candidateEvidence} from './build-candidate.mjs';
import {upstreamCommit,lockSha256} from './build-upstream.mjs';
const root=fileURLToPath(new URL('../../',import.meta.url));
const maxInput=32*1024*1024;
export function options(args){
  const o={all:false,fetch:false,build:true,corpus:path.join(root,'_scratch/xdw-corpus/documents'),out:path.join(root,'_scratch/xdw-corpus/run'),upstream:process.env.XDW_UPSTREAM_CLI};
  for(let i=0;i<args.length;i++){const a=args[i];if(a==='--all')o.all=true;else if(a==='--fetch')o.fetch=true;else if(a==='--no-build')o.build=false;else if(['--corpus','--out','--upstream'].includes(a)){if(!args[i+1]||args[i+1].startsWith('--'))throw Error(`missing ${a} value`);o[a.slice(2)]=path.resolve(args[++i]);}else throw Error(`unknown option ${a}`);}return o;
}
export function readManifest(){
  const m=JSON.parse(fs.readFileSync(new URL('manifest.json',import.meta.url),'utf8'));
  if(m.schema!==1||m.documents.length!==43||m.documents.filter(d=>d.default).length!==6)throw Error('manifest cardinality mismatch');
  const ids=new Set();for(const d of m.documents){if(typeof d.id!=='string'||!d.id||d.id==='.'||d.id==='..'||/[\\/\x00-\x1f]/.test(d.id)||ids.has(d.id)||!Number.isSafeInteger(d.size)||d.size<=0||d.size>maxInput||!/^https?:\/\//.test(d.url)||!(d.sha256===null||/^[a-f0-9]{64}$/.test(d.sha256)))throw Error('invalid pinned manifest');ids.add(d.id);}return m;
}
export function selectDocuments(manifest,all){
  return {documents:manifest.documents.filter(d=>d.sha256&&(all||d.default)),excluded:manifest.documents.filter(d=>!d.sha256).map(d=>({id:d.id,status:'EXCLUDED',reason:'unavailable source excluded by revised acceptance',observedStatus:d.observedStatus}))};
}
export function validateInput(bytes,d){
  if(bytes.length!==d.size||bytes.length>maxInput)throw Error('input size differs from pinned manifest');
  if(bytes.subarray(0,16).toString('hex')!==d.first16)throw Error('input magic differs from pinned manifest');
  if(!d.sha256)throw Error('source has no verified content hash; review required before comparison');
  if(sha256(bytes)!==d.sha256)throw Error('input SHA256 mismatch');
}
async function input(d,o){
  const dir=fs.realpathSync(o.corpus);const file=path.join(dir,d.id);
  if(fs.existsSync(file)){
    const actual=fs.realpathSync(file);if(path.dirname(actual)!==dir||!fs.statSync(actual).isFile()||fs.statSync(actual).size>maxInput)throw Error('unsafe local input');
    validateInput(fs.readFileSync(actual),d);return actual;
  }
  if(!o.fetch)throw Error(`local input missing (${d.observedStatus}); use --fetch to explicitly retrieve pinned public source`);
  let url=new URL(d.url);const host=url.host;let response;
  for(let redirects=0;redirects<5;redirects++){
    response=await fetch(url,{redirect:'manual',signal:AbortSignal.timeout(60000)});
    if([301,302,303,307,308].includes(response.status)){await response.body?.cancel();url=new URL(response.headers.get('location'),url);if(!['http:','https:'].includes(url.protocol)||(d.url.startsWith('https:')&&url.protocol!=='https:')||url.host!==host)throw Error('cross-host or non-HTTPS redirect refused');continue;}break;
  }
  if(!response.ok){await response.body?.cancel();throw Error(`HTTP ${response.status}`);}
  const chunks=[];let size=0;
  for await(const c of response.body){size+=c.length;if(size>maxInput||size>d.size)throw Error('download exceeds pinned size');chunks.push(c);}
  const bytes=Buffer.concat(chunks);validateInput(bytes,d);fs.writeFileSync(file,bytes,{flag:'wx'});return file;
}
export function runBounded(command,args,{node=false}={}){
  const p=spawnSync('prlimit',[`--as=${node?8589934592:2147483648}`,'--cpu=60','--',command,...args],{cwd:root,encoding:'utf8',timeout:90000,maxBuffer:32*1024*1024,killSignal:'SIGKILL'});
  if(p.error||p.status!==0)throw Error(`${p.error?.message??`exit ${p.status}, signal ${p.signal}`}: ${(p.stderr??'').slice(0,2000)}`);
  return p.stdout;
}
export async function main(args=process.argv.slice(2)){
  let o,report;try{
    o=options(args);const manifest=readManifest();const selection=selectDocuments(manifest,o.all);const docs=selection.documents;
    if(!path.resolve(o.out).startsWith(path.join(root,'_scratch')+path.sep))throw Error('output must be under checkout _scratch');
    fs.mkdirSync(o.corpus,{recursive:true});fs.mkdirSync(o.out,{recursive:true});
    if(!fs.realpathSync(o.out).startsWith(fs.realpathSync(path.join(root,'_scratch'))+path.sep))throw Error('reports must stay under this checkout _scratch (document-derived content is not publishable)');
    if(fs.readdirSync(o.out).some(n=>fs.lstatSync(path.join(o.out,n)).isSymbolicLink()))throw Error('symlink in report directory');
    report={schema:1,status:'ERROR',mode:o.all?'acquired32':'default6',excluded:selection.excluded,oracle:'upstream Rust CLI, NOT genuine DocuWorks',upstreamCommit:manifest.upstream,manifestSha256:sha256(fs.readFileSync(new URL('manifest.json',import.meta.url))),candidateCommit:spawnSync('git',['rev-parse','HEAD'],{cwd:root,encoding:'utf8'}).stdout.trim(),results:[]};
    let buildError=null;try{if(o.build)report.candidateSources=buildCandidate();else report.candidateSources=candidateEvidence();}catch(e){buildError=e.message;}
    let upstreamError=null;try{if(!o.upstream||!fs.statSync(o.upstream).isFile())throw Error('set --upstream or XDW_UPSTREAM_CLI to the approved pinned upstream build');report.upstreamBinarySha256=sha256(fs.readFileSync(o.upstream));const proof=JSON.parse(fs.readFileSync(o.upstream+'.provenance.json','utf8'));if(proof.binarySha256!==report.upstreamBinarySha256||proof.upstreamCommit!==upstreamCommit||proof.lockSha256!==lockSha256)throw Error('upstream provenance/binary mismatch');report.upstreamBuild=proof;}catch(e){upstreamError=e.message;}
    for(const d of docs){const r={id:d.id,inputSha256:d.sha256,status:'ERROR',stage:'fetch'};report.results.push(r);let file;
      try{file=await input(d,o);}catch(e){r.reason=e.message;continue;}
      if(buildError){r.stage='candidate-build';r.reason=buildError;continue;}if(upstreamError){r.stage='upstream-build';r.reason=upstreamError;continue;}
      try{
        r.stage='upstream';const oracle={};for(const command of ['pages','render','text'])oracle[command]=runBounded(o.upstream,[command,file]);oracle.visibleText=oracle.text;oracle.text=runBounded(o.upstream,['text',file,'--include-hidden']);
        fs.writeFileSync(path.join(o.out,d.id+'.oracle.json'),JSON.stringify(oracle));
        r.stage='candidate';const candidate=JSON.parse(runBounded(process.execPath,['--max-old-space-size=512','compat/xdw-corpus/candidate.mjs',file],{node:true}));
        fs.writeFileSync(path.join(o.out,d.id+'.candidate.json'),JSON.stringify(candidate));
        r.stage='input-recheck';validateInput(fs.readFileSync(file),d);r.stage='compare';Object.assign(r,compareChannels(oracle,candidate));
      }catch(e){r.reason=e.message;}
    }
    report.counts=Object.fromEntries(['PASS','DIFF','ERROR'].map(s=>[s,report.results.filter(r=>r.status===s).length]));report.status=report.counts.ERROR?'ERROR':report.counts.DIFF?'DIFF':'PASS';
    fs.writeFileSync(path.join(o.out,'report.json'),JSON.stringify(report,null,2)+'\n');
  }catch(e){report={status:'ERROR',stage:'configuration',reason:e.message};}
  console.log(JSON.stringify(report,null,2));return report.status==='PASS'?0:report.status==='DIFF'?1:2;
}
if(process.argv[1]&&import.meta.url===pathToFileURL(path.resolve(process.argv[1])).href)process.exitCode=await main();
