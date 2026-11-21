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
import {tierCases, requireImageGeometry} from './tiers.mjs';

const [output, rendererDir, moonEvidence, runtimeBase, tier, action] = process.argv.slice(2);
assert.ok(output && rendererDir && moonEvidence && /^[0-9a-f]{40}$/.test(runtimeBase??''), 'usage: run.mjs NEW_RAW_JSON VERIFIED_RENDERER_DIR MOON_VERSION_TXT MOON_RUNTIME_COMMIT [medium|large [qualify]]');
assert.ok(tier===undefined || ['medium','large'].includes(tier));
assert.ok(action===undefined || (tier && action==='qualify'));
const timingRounds=tier?3:5, warmSamples=tier?3:5, repeats=tier?3:60;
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
const cases=tier?tierCases(tier):Object.fromEntries(Object.entries(fixtureBytes()).map(([file,bytes])=>[file,{bytes}]));
const inputs=Object.fromEntries(Object.entries(cases).map(([file,item])=>[file,{sha256:hash(item.bytes),bytes:item.bytes.length,plan:item.plan}]));
let requestLog;
const server=createServer((req,res)=>{
  const headers={'Cache-Control':'no-store'};
  if(req.url==='/'){
    // Preserve the exact upstream release entry rather than impersonating it.
    const html='<!doctype html><meta charset="utf-8"><script type="importmap">{"imports":{"@bdfkit/convert":"/go/index.js"}}</script>';
    return res.writeHead(200,{...headers,'Content-Type':'text/html'}).end(html);
  }
  if(req.url.startsWith('/input/')){
    const item=cases[req.url.slice('/input/'.length)];
    if(item)return res.writeHead(200,{...headers,'Content-Type':'application/octet-stream'}).end(item.bytes);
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
  const bytes=Buffer.from(value.bdf,'base64');
  const doc=await BdfDocument.open(new BufferSource(bytes));
  const views=[];
  for(const view of doc.manifest.views) views.push({id:view.id,sizes:view.pages.map(p=>[p.w,p.h]),
    index:(await doc.textIndex(view)).map(x=>[x.a,x.text])});
  const plan=cases[file].plan;
  if(!plan){
    assert.deepEqual(views,expectedViews[file]);
    return {bytes:bytes.length,sha256:hash(bytes),views,warnings};
  }
  const physical=views.find(v=>v.id===plan.view);
  assert.equal(physical?.sizes.length,plan.pages,'physical pages');
  assert.ok(physical.sizes.every(([w,h])=>w===plan.width&&h===plan.height),'physical dimensions');
  for(const x of plan.matches)if(x.title)assert.ok(physical.index.some(([i,t])=>i===x.i&&t===x.title),'missing '+x.title);
  const imageSet=new Set(doc.manifest.parts.filter(p=>p.t==='img').map(p=>p.h));
  assert.ok(imageSet.size>=plan.embeddedImages,'missing distinct image parts');
  const imagesUsed=new Set();
  const seen=new Map();
  async function fromObject(h,stack=new Set()){
    assert.ok(!stack.has(h)&&stack.size<32,'invalid object dependencies');
    if(seen.has(h))return seen.get(h);
    stack.add(h);
    const o=await doc.object(h);
    const refs=new Set(o.images.filter(x=>imageSet.has(x)));
    for(const obj of o.objects)for(const link of await fromObject(obj,stack))refs.add(link);
    stack.delete(h);
    seen.set(h,refs);
    return refs;
  }
  const def=doc.manifest.views.find(v=>v.id===plan.view);
  for(const page of def.pages){
    const found=new Set();
    for(const layer of page.layers)for(const h of await fromObject(layer.obj))found.add(h);
    assert.ok(found.size>0,'physical page without a referenced image');
    for(const h of found)imagesUsed.add(h);
  }
  assert.ok(imagesUsed.size>=plan.embeddedImages,'missing reachable distinct images');
  return {bytes:bytes.length,sha256:hash(bytes),views,warnings,imagesUsed:imagesUsed.size};
};

async function inspectSentinels(page,file,value) {
  return page.evaluate(async ({file,bytes,marks,geometry})=>{
    const {bdf_create_viewer:make}=await import('/verify/browser.js');
    const mount=document.createElement('section'); mount.style.cssText='position:fixed;inset:0;background:white'; document.body.append(mount);
    const viewer=make(mount,{workerUrl:'/verify/render_worker.js',layout:'single'});
    const ink=[];
    try {
      await viewer.open({kind:'buffer',buffer:Uint8Array.from(atob(bytes),c=>c.charCodeAt(0)).buffer});
      for(const {i,color} of marks){
        viewer.scrollToPage(i);
        const until=performance.now()+5000;
        while(true){
          const c=mount.querySelector('div[data-bdf-page="'+i+'"] canvas');
          if(c?.dataset.loaded==='ready'){
            const rgba=c.getContext('2d').getImageData(0,0,c.width,c.height).data;
            let count=0;
            for(let j=0;j<rgba.length;j+=4){
              if(rgba[j+3]!==255)continue;
              if(color){
                if(color.every((a,c)=>Math.abs(a-rgba[j+c])<=3))count++;
                continue;
              }
              if(file.endsWith('.pdf')
                ? i===0?rgba[j]>210&&rgba[j+1]<50&&rgba[j+2]<50:rgba[j]<50&&rgba[j+1]<50&&rgba[j+2]>210
                : rgba[j]<100&&rgba[j+1]<100&&rgba[j+2]<100)count++;
            }
            if(count<(color?32:5))throw Error('insufficient content ink '+file+' page '+i);
            if(geometry&&color){
              // Ignore incidental specks in the texture. The fixed center
              // rectangle is the only large, horizontally continuous marker.
              let minX=c.width,minY=c.height,maxX=-1,maxY=-1;
              for(let y=0;y<c.height;y++){
                let start=-1;
                for(let x=0;x<=c.width;x++){
                  const off=(y*c.width+x)*4;
                  const match=x<c.width&&rgba[off+3]===255&&color.every((a,j)=>Math.abs(a-rgba[off+j])<=3);
                  if(match){if(start<0)start=x;continue;}
                  if(start>=0&&x-start>=60){
                    minX=Math.min(minX,start);maxX=Math.max(maxX,x-1);
                    minY=Math.min(minY,y);maxY=Math.max(maxY,y);
                  }
                  start=-1;
                }
              }
              if(maxX<0)throw Error('missing marker geometry '+file+' page '+i);
              ink.push({page:i,count,box:[minX,minY,maxX-minX+1,maxY-minY+1],canvas:[c.width,c.height]});
            }else ink.push(count);
            break;
          }
          if(performance.now()>=until)throw Error('renderer deadline '+file);
          await new Promise(requestAnimationFrame);
        }
      }
      return ink;
    }finally{viewer.destroy();mount.remove();}
  },{file,bytes:value.bdf,marks:cases[file].plan?.matches??[{i:0},{i:1}],geometry:!!tier});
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

const health=()=>{
  const {pssKiB}=pss();
  if(pssKiB>=1.5*1024*1024)throw Error('observed Chromium PSS cap');
  const available=Number(readFileSync('/proc/meminfo','utf8').match(/^MemAvailable:\s+(\d+) kB$/m)?.[1]);
  if(!Number.isFinite(available)||available<12*1024*1024)throw Error('host memory safety reserve');
};
const launcher=async (f,maxMs=60000)=>{
  const browser=await chromium.launch({timeout:10000});
  let timer,monitor;
  try{
    const ctx=await browser.newContext({viewport:{width:1120,height:960},serviceWorkers:'block',deviceScaleFactor:1});
    const page=await ctx.newPage();
    await page.goto(url);
    const watch=new Promise((_,reject)=>{
      timer=setTimeout(()=>reject(Error('arm timed out')),maxMs);
      if(tier)monitor=setInterval(()=>{try{health();}catch(e){reject(e);}},150);
    });
    return await Promise.race([f(page,browser.version()),watch]);
  }finally{
    clearTimeout(timer);clearInterval(monitor);
    requestLog=null;
    await browser.close();
  }
};
const setup=async (page,file,side)=>{
  await ready(page,side);
  await page.evaluate(async file=>{
    const r=await fetch('/input/'+file);
    if(!r.ok)throw Error('input not available');
    window.benchInput=new Uint8Array(await r.arrayBuffer());
    window.benchSerialize=r=>{
      const b=new Uint8Array(r.bdf);
      let text='';
      for(let i=0;i<b.length;i+=0x8000)text+=String.fromCharCode(...b.subarray(i,i+0x8000));
      return {format:r.format,bdf:btoa(text),warnings:r.warnings};
    };
  },file);
};
const qualify=async (file,side)=>launcher(async (page,version)=>{
  await setup(page,file,side);
  const value=await page.evaluate(async file=>{
    const convert=await window.benchReady();
    return window.benchSerialize(await convert(window.benchInput,file));
  },file);
  const checked=await readBdf(value,file);
  const ink=await inspectSentinels(page,file,value);
  return {side,chromium:version,checked,ink};
});
const attempt=async (file,side,round)=>{
  return launcher(async (page,version)=>{
    await setup(page,file,side);
    requestLog=[];
    const cold=await page.evaluate(async file=>{
      const bytes=window.benchInput;
      const stamp=performance.now();
      const convert=await window.benchReady();
      const started=performance.now();
      const result=await convert(bytes,file);
      const ends=performance.now();
      window.benchConvert=convert;
      return {coldMs:ends-stamp,callAfterReadyMs:ends-started,cold:window.benchSerialize(result)};
    },file);
    const requests=requestLog; requestLog=null;
    assert.ok(requests.length===Object.keys(metadata).filter(p=>p.startsWith('/'+side+'/')).length,'cold assets not reconciled');
    assert.equal(new Set(requests.map(x=>x.path)).size,requests.length);
    for(const entry of requests){
      assert.ok(entry.path.startsWith('/'+side+'/'));
      assert.equal(entry.status,200, 'cold response must be HTTP 200');
      assert.equal(entry.encodedBodyBytes,metadata[entry.path].br);
    }
    const warm=await page.evaluate(async ({file,samples})=>{
      const convert=window.benchConvert, bytes=window.benchInput;
      await convert(bytes,file);
      const warm=[];
      for(let i=0;i<samples;i++){
        const start=performance.now(); const r=await convert(bytes,file);
        const ms=performance.now()-start;
        const digest=[...new Uint8Array(await crypto.subtle.digest('SHA-256',new Uint8Array(r.bdf)))].map(x=>x.toString(16).padStart(2,'0')).join('');
        warm.push({ms,digest,format:r.format,warnings:r.warnings??[]});
      }
      return warm;
    },{file,samples:warmSamples});
    const checked=await readBdf(cold.cold,file);
    for(const item of warm){
      assert.equal(item.digest,checked.sha256,'unstable within-engine BDF');
      assert.equal(item.format,file.split('.').at(-1));
      assert.deepEqual(item.warnings,checked.warnings);
    }
    let ink=null;
    if(round===0&&!tier){
      ink=await inspectSentinels(page,file,cold.cold);
    }
    if(round===0){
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
    await setup(page,file,side);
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
      value=await page.evaluate(async ({file,side,repeats,tier})=>{
        const bytes=window.benchInput;
        let r;
        for(let i=0;i<repeats;i++){
          if(side==='empty')await new Promise(resolve=>{window.emptyForPss.onmessage=resolve;window.emptyForPss.postMessage(1);});
          else r=await window.convertForPss(bytes,file);
          if(tier||(i+1)%10===0)await new Promise(r=>setTimeout(r,tier?30:10));
        }
        window.pssResult=r;
      },{file,side,repeats,tier});
      observe('trace-end');
    }finally{clearInterval(timer);}
    await sleep(250);
    const retained=capturePss(pss,failures,'retained');
    value=await page.evaluate(()=>window.pssResult?window.benchSerialize(window.pssResult):null);
    if(value)await readBdf(value,file);
    return {kind:'memory',file,side,chromium:version,baseline,retained,trace,
      failure:failures.length?failures.join('; '):null};
  },40000);
};

try{
  const rows=[], admissions={};
  let browserVersion;
  for(const file of Object.keys(cases)){
    if(tier){
      const sides={};
      try{
        for(const side of ['go','moon']){
          const q=await qualify(file,side); sides[side]=q; browserVersion=q.chromium;
        }
        assert.deepEqual(sides.go.checked.views,sides.moon.checked.views,'view semantics differ');
        assert.deepEqual(sides.go.checked.warnings,sides.moon.checked.warnings,'warnings differ');
        requireImageGeometry(sides,cases[file].plan);
        admissions[file]={admitted:true,sides};
      }catch(error){admissions[file]={admitted:false,reason:String(error).slice(0,220),sides};}
    }
    if(action||admissions[file]?.admitted===false)continue;
    const timed=[];
    try{
      for(let round=0;round<timingRounds;round++){
        for(const side of round%2===0?['go','moon']:['moon','go'])timed.push(await attempt(file,side,round));
      }
      browserVersion=timed[0].chromium;
      if(tier)for(const row of timed)assert.deepEqual(row.checked,admissions[file].sides[row.side].checked);
      else{
        const pair=timed.filter(r=>r.round===0);
        assert.deepEqual(pair[0].ink,pair[1].ink,'pixel sentinel counts differ');
      }
      rows.push(...timed);
    }catch(error){
      if(!tier)throw error;
      admissions[file].timingFailure=String(error).slice(0,220);continue;
    }
    for(const side of ['empty','go','moon']){
      try{rows.push(await memory(file,side));}
      catch(error){if(!tier)throw error;rows.push({kind:'memory',file,side,failure:String(error).slice(0,220)});}
    }
  }
  const data={schema:tier?2:1,tier,qualificationOnly:!!action,profile:{timingRounds,warmSamples,repeats},measuredAt:new Date().toISOString(),
    environment:{os:release(),arch:arch(),cpu:cpus()[0].model,node:process.version,chromium:browserVersion,zlib:process.versions.zlib,brotli:process.versions.brotli},
    source:{moonBase:runtimeBase,moonToolchain:(await readFile(moonEvidence,'utf8')).split('\n').map(s=>s.split(' /')[0]).filter(Boolean),go},
    inputs,assets:metadata,admissions,rows};
  await writeFile(output,JSON.stringify(data)+'\n',{flag:'wx'});
  console.log(rows.length,'raw records',output);
}finally{await new Promise(r=>server.close(r));}
