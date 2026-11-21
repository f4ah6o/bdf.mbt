import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {execFileSync} from 'node:child_process';
import {readFile, writeFile} from 'node:fs/promises';
import {readdirSync, readFileSync} from 'node:fs';
import {createServer} from 'node:http';
import {homedir, release, cpus, arch} from 'node:os';
import {join, resolve} from 'node:path';
import {brotliCompressSync, gzipSync, constants as z} from 'node:zlib';
import {chromium} from 'playwright';
import {BdfDocument, BufferSource} from '@bdfkit/core';
import {fixtureBytes, expectedViews} from './fixtures.mjs';
import {capturePss} from './memory.mjs';

const [output, rendererDir, moonEvidence, runtimeBase] = process.argv.slice(2);
assert.ok(output && rendererDir && moonEvidence && /^[0-9a-f]{40}$/.test(runtimeBase??''), 'usage: run.mjs NEW_RAW_JSON VERIFIED_RENDERER_DIR MOON_VERSION_TXT MOON_RUNTIME_COMMIT');
const self = import.meta.dirname;
const root = resolve(self, '../..');
const hash = (data, kind='sha256', encoding='hex') => createHash(kind).update(data).digest(encoding);
const git = (...args) => execFileSync('git',args,{cwd:root,encoding:'utf8'}).trim();
assert.equal(git('rev-parse',runtimeBase),runtimeBase);
assert.equal(git('diff','--name-only',runtimeBase,'--','.',':(exclude)compat/browser-benchmark/**',
  ':(exclude)issues/open/20261113-upstream-performance-comparison.md'),'','Moon runtime differs from its stated base');
const lock = JSON.parse(await readFile(join(root,'package-lock.json'),'utf8')).packages;
const go = {};
const loadNpm = async (name, assets) => {
  const entry = lock['node_modules/@bdfkit/'+name];
  assert.equal(entry.version,'0.2.1');
  const [alg, digest] = entry.integrity.split('-');
  assert.equal(alg,'sha512');
  const h = Buffer.from(digest,'base64').toString('hex');
  const archive = join(homedir(),'.npm/_cacache/content-v2/sha512',h.slice(0,2),h.slice(2,4),h.slice(4));
  assert.equal(hash(await readFile(archive),alg,'base64'),digest,'npm archive integrity');
  const get = file => execFileSync('tar',['-xOf',archive,'package/'+file],{maxBuffer:40*2**20});
  const info = JSON.parse(get('package.json'));
  assert.equal(info.name,'@bdfkit/'+name);
  assert.equal(info.version,entry.version);
  for(const asset of assets) assert.ok(get('dist/'+asset).equals(await readFile(join(root,'node_modules/@bdfkit',name,'dist',asset))),name+' '+asset);
  go[name]={registry:entry.resolved, version:entry.version, integrity:entry.integrity, sourceCommit:info.gitHead??null};
};
await loadNpm('convert',['index.js','worker.js']);
await loadNpm('convert-all',['index.js','converter.wasm']);
const moonPath='_build/wasm-gc/release/build/bridge/wasm/wasm.wasm';
const sources={
  '/go/release.js':'node_modules/@bdfkit/convert-all/dist/index.js',
  '/go/index.js':'node_modules/@bdfkit/convert/dist/index.js',
  '/go/worker.js':'node_modules/@bdfkit/convert/dist/worker.js',
  '/go/converter.wasm':'node_modules/@bdfkit/convert-all/dist/converter.wasm',
  '/moon/worker.js':'compat/browser-benchmark/moon-worker.js',
  '/moon/wasm-gc.js':'site/assets/wasm-gc.js',
  '/moon/wasm-gc.wasm':moonPath,
  '/verify/browser.js':resolve(rendererDir,'browser.js'),
  '/verify/render_worker.js':resolve(rendererDir,'render_worker.js'),
};
const assets=new Map();
const metadata={};
for(const [path,file] of Object.entries(sources)) {
  const raw=await readFile(resolve(root,file));
  const br=brotliCompressSync(raw,{params:{[z.BROTLI_PARAM_QUALITY]:6}});
  metadata[path]={sha256:hash(raw),raw:raw.byteLength, gzip:gzipSync(raw,{level:9}).byteLength, br:br.byteLength};
  assets.set(path,br);
}
const fixtures=fixtureBytes();
const inputs=Object.fromEntries(Object.entries(fixtures).map(([file,bytes])=>[file,{sha256:hash(bytes),bytes:bytes.length}]));
let requestLog;
const server=createServer((req,res)=>{
  const headers={'Cache-Control':'no-store'};
  if(req.url==='/'){
    // Preserve the exact upstream release entry rather than impersonating it.
    const html='<!doctype html><meta charset="utf-8"><script type="importmap">{"imports":{"@bdfkit/convert":"/go/index.js"}}</script>';
    return res.writeHead(200,{...headers,'Content-Type':'text/html'}).end(html);
  }
  const body=assets.get(req.url);
  if(!body)return res.writeHead(404,headers).end();
  if (!/(^|[, ])br([, ]|$)/.test(req.headers['accept-encoding']??'')) return res.writeHead(406,headers).end();
  const response={...headers,'Content-Type':req.url.endsWith('.wasm')?'application/wasm':'text/javascript',
    'Content-Encoding':'br','Content-Length':body.length};
  requestLog?.push({path:req.url,encodedBodyBytes:body.length,status:200,encoding:'br',cache:'no-store'});
  return res.writeHead(200,response).end(body);
});
await new Promise(ok=>server.listen(0,'127.0.0.1',ok));
const url='http://127.0.0.1:'+server.address().port+'/';

const readBdf = async (value,file) => {
  assert.equal(value.format,file.split('.').at(-1));
  const warnings=file.endsWith('.pdf')?[]:['no fonts found; text is laid out with estimated metrics and not embedded'];
  assert.deepEqual(value.warnings??[],warnings);
  const bytes=Uint8Array.from(value.bdf);
  const doc=await BdfDocument.open(new BufferSource(bytes));
  const views=[];
  for(const view of doc.manifest.views) views.push({id:view.id,sizes:view.pages.map(p=>[p.w,p.h]),
    index:(await doc.textIndex(view)).map(x=>[x.a,x.text])});
  assert.deepEqual(views,expectedViews[file]);
  return {bytes:bytes.length,sha256:hash(bytes),views,warnings};
};

async function inspectSentinels(page,file,value) {
  return page.evaluate(async ({file,bytes})=>{
    const {bdf_create_viewer:make}=await import('/verify/browser.js');
    const mount=document.createElement('section'); mount.style.cssText='position:fixed;inset:0;background:white'; document.body.append(mount);
    const viewer=make(mount,{workerUrl:'/verify/render_worker.js',layout:'single'});
    const ink=[];
    try {
      await viewer.open({kind:'buffer',buffer:Uint8Array.from(bytes).buffer});
      for(let i=0;i<2;i++){
        viewer.scrollToPage(i);
        const until=performance.now()+5000;
        while(true){
          const c=mount.querySelector('div[data-bdf-page="'+i+'"] canvas');
          if(c?.dataset.loaded==='ready'){
            const rgba=c.getContext('2d').getImageData(0,0,c.width,c.height).data;
            let count=0;
            for(let j=0;j<rgba.length;j+=4){
              if(rgba[j+3]!==255)continue;
              if(file.endsWith('.pdf')
                ? i===0?rgba[j]>210&&rgba[j+1]<50&&rgba[j+2]<50:rgba[j]<50&&rgba[j+1]<50&&rgba[j+2]>210
                : rgba[j]<100&&rgba[j+1]<100&&rgba[j+2]<100)count++;
            }
            if(count<5)throw Error('insufficient content ink '+file+' page '+i);
            ink.push(count); break;
          }
          if(performance.now()>=until)throw Error('renderer deadline '+file);
          await new Promise(requestAnimationFrame);
        }
      }
      return ink;
    }finally{viewer.destroy();mount.remove();}
  },{file,bytes:value.bdf});
}

async function ready(page,side) {
  await page.evaluate(side=>{
    window.benchReady=async()=>{
      if(side==='go'){
        const {createAllConverter}=await import('/go/release.js');
        const api=createAllConverter();
        const names=(await api.ready).map(x=>x.name);
        if(!['pdf','docx','pptx'].every(name=>names.includes(name)))throw Error('upstream missing format');
        return (bytes,name)=>api.convert(bytes,{name});
      }
      const w=new Worker('/moon/worker.js',{type:'module'});
      let id=0;const pending=new Map();
      w.addEventListener('message',({data})=>{
        const p=pending.get(data.id);
        if(p){pending.delete(data.id);data.ok?p.resolve(data.result):p.reject(Error(data.error));}
      });
      w.addEventListener('error',e=>{for(const p of pending.values())p.reject(Error(e.message));pending.clear();});
      const call=request=>new Promise((resolve,reject)=>{const key=id++;pending.set(key,{resolve,reject});w.postMessage({...request,id:key});});
      await call({init:true});
      return (bytes,name)=>call({bytes,name});
    };
  },side);
}

function browsersInTree(){
  const get=path=>readFileSync(path,'utf8');
  const seen=new Set([process.pid]); const ids=[];
  function walk(pid){
    for(const task of readdirSync('/proc/'+pid+'/task')){
      let v;
      try{v=get('/proc/'+pid+'/task/'+task+'/children');}catch(e){if(e.code==='ENOENT'||e.code==='ESRCH')continue;throw e;}
      for(const s of v.trim().split(/\s+/).filter(Boolean)){
        const c=Number(s);
        if(seen.has(c))continue;
        seen.add(c);ids.push(c);walk(c);
      }
    }
  }
  walk(process.pid);
  return ids.filter(pid=>/chrome|chromium/.test(get('/proc/'+pid+'/comm')));
}
function pss(){
  const out={roles:{},pssKiB:0};
  for(const pid of browsersInTree()){
    const base='/proc/'+pid+'/';
    const role=(readFileSync(base+'cmdline','utf8').match(/--type=([a-z-]+)/)??[])[1]??'browser';
    const value=Number(readFileSync(base+'smaps_rollup','utf8').match(/^Pss:\s+(\d+) kB$/m)?.[1]);
    assert.ok(Number.isFinite(value),'PSS unavailable');
    out.roles[role]=(out.roles[role]??0)+1;
    out.pssKiB+=value;
  }
  assert.equal(out.roles.browser,1);
  assert.ok(out.roles.renderer>0);
  return out;
}

const launcher=async f=>{
  const browser=await chromium.launch();
  try{
    const ctx=await browser.newContext({viewport:{width:1120,height:960}, serviceWorkers:'block',deviceScaleFactor:1});
    const page=await ctx.newPage();
    await page.goto(url);
    return await f(page,browser.version());
  }finally{await browser.close();}
};
const attempt=async (file,side,round)=>{
  return launcher(async (page,version)=>{
    await ready(page,side);
    requestLog=[];
    const cold=await page.evaluate(async ({file,input})=>{
      const bytes=Uint8Array.from(input);
      const stamp=performance.now();
      const convert=await window.benchReady();
      const started=performance.now();
      const result=await convert(bytes,file);
      const ends=performance.now();
      window.benchConvert=convert;
      window.benchInput=bytes;
      return {coldMs:ends-stamp,callAfterReadyMs:ends-started,cold:{format:result.format,bdf:[...new Uint8Array(result.bdf)],warnings:result.warnings}};
    },{file,input:[...fixtures[file]]});
    const requests=requestLog; requestLog=null;
    assert.ok(requests.length===Object.keys(metadata).filter(p=>p.startsWith('/'+side+'/')).length,'cold assets not reconciled');
    assert.equal(new Set(requests.map(x=>x.path)).size,requests.length);
    for(const entry of requests){
      assert.ok(entry.path.startsWith('/'+side+'/'));
      assert.equal(entry.status,200, 'cold response must be HTTP 200');
      assert.equal(entry.encodedBodyBytes,metadata[entry.path].br);
    }
    const warm=await page.evaluate(async file=>{
      const convert=window.benchConvert, bytes=window.benchInput;
      await convert(bytes,file);
      const samples=[];
      for(let i=0;i<5;i++){
        const start=performance.now();
        const result=await convert(bytes,file);
        const ms=performance.now()-start;
        samples.push({ms,result:{format:result.format,bdf:[...new Uint8Array(result.bdf)],warnings:result.warnings}});
      }
      return samples;
    },file);
    const checked=await readBdf(cold.cold,file);
    for(const item of warm)assert.deepEqual(await readBdf(item.result,file),checked,'unstable within-engine BDF');
    let ink=null;
    if(round===0){
      ink=await inspectSentinels(page,file,cold.cold);
      const rejected=await page.evaluate(async file=>{
        try{await window.benchConvert(new Uint8Array([0,1,2,3]),file);return false;}catch{return true;}
      },file);
      assert.equal(rejected,true,'corrupt fixture incorrectly accepted');
    }
    return {kind:'time',file,side,round,chromium:version,coldMs:cold.coldMs,callAfterReadyMs:cold.callAfterReadyMs,
      warmMs:warm.map(x=>x.ms),requests,checked,ink,rejectedCorrupt:round===0?true:null};
  });
};
const sleep=ms=>new Promise(r=>setTimeout(r,ms));
const memory=async (file,side)=>{
  return launcher(async (page,version)=>{
    await ready(page,side);
    if(side!=='empty')await page.evaluate(async()=>{window.convertForPss=await window.benchReady();});
    else await page.evaluate(async()=>{
      const worker=new Worker(URL.createObjectURL(new Blob(['onmessage=()=>postMessage(1)'])));
      window.emptyForPss=worker;
      await new Promise(r=>{worker.onmessage=r;worker.postMessage(1);});
    });
    await sleep(120);
    const failures=[];
    const baseline=capturePss(pss,failures,'baseline');
    const trace=[]; const t0=performance.now();
    const observe=phase=>{
      const reading=capturePss(pss,failures,phase);
      if(reading)trace.push({ms:performance.now()-t0,...reading});
    };
    const timer=setInterval(()=>observe('trace'),30);
    let value;
    try{
      value=await page.evaluate(async ({file,input,side})=>{
        const bytes=Uint8Array.from(input);
        let r;
        for(let i=0;i<60;i++){
          if(side==='empty')await new Promise(resolve=>{window.emptyForPss.onmessage=resolve;window.emptyForPss.postMessage(1);});
          else r=await window.convertForPss(bytes,file);
          if((i+1)%10===0)await new Promise(r=>setTimeout(r,10));
        }
        return r?{format:r.format,bdf:[...new Uint8Array(r.bdf)],warnings:r.warnings}:null;
      },{file,input:[...fixtures[file]],side});
      observe('trace-end');
    }finally{clearInterval(timer);}
    await sleep(250);
    const retained=capturePss(pss,failures,'retained');
    if(value)await readBdf(value,file);
    return {kind:'memory',file,side,chromium:version,baseline,retained,trace,
      failure:failures.length?failures.join('; '):null};
  });
};

try{
  const rows=[];
  // A cold profile per arm; warm repetitions in the same initialized arm.
  for(let round=0;round<5;round++)for(const file of Object.keys(fixtures))
    for(const side of round%2===0?['go','moon']:['moon','go']){rows.push(await attempt(file,side,round));}
  for(const file of Object.keys(fixtures)){
    const pair=rows.filter(r=>r.file===file&&r.round===0);
    assert.deepEqual(pair[0].ink,pair[1].ink,'pixel sentinel counts differ');
    for(const side of ['empty','go','moon'])rows.push(await memory(file,side));
  }
  const data={schema:1,measuredAt:new Date().toISOString(),environment:{os:release(),arch:arch(),cpu:cpus()[0].model,
    node:process.version,chromium:rows[0].chromium, zlib:process.versions.zlib,brotli:process.versions.brotli},
    source:{moonBase:runtimeBase,moonToolchain:(await readFile(moonEvidence,'utf8')).split('\n').map(s=>s.split(' /')[0]).filter(Boolean),go},
    inputs,assets:metadata,rows};
  await writeFile(output,JSON.stringify(data)+'\n',{flag:'wx'});
  console.log(rows.length,'raw records',output);
}finally{await new Promise(r=>server.close(r));}
