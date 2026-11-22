import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {readFile} from 'node:fs/promises';
import {createServer} from 'node:http';
import {extname,resolve,sep} from 'node:path';
import {chromium} from 'playwright';
import {checkDefaultControls,checkBatchExports} from './default-controls.mjs';
import {checkNatural} from './natural-test.mjs';
import {checkBasicInlineRasterDelta} from './inline-raster-batch-guard.mjs';
import {BdfDocument,BufferSource,decodeTextIndex} from '@bdfkit/core';

const site=resolve('_build/pages'), reference=process.env.BDF_DOCX_REFERENCE_SITE;
assert.ok(reference,'Set BDF_DOCX_REFERENCE_SITE to the #253 site');
const digest=b=>createHash('sha256').update(b).digest('hex');
const old=await readFile(resolve(reference,'native_converter_worker.js'));
assert.equal(digest(old),'f9c1baa22434156a3a310792a6f623e038cb2c5fc02aad8f4f00930fc639e158');
const fixedNatural=await readFile(resolve(process.env.BDF_DOCX_NATURAL_REFERENCE_SITE??'', 'native_converter_worker.js'));
assert.equal(digest(fixedNatural),'adff95d6a808918f36cece4757a908710246c64b482a20aaaea8f8a94f189ec6','set BDF_DOCX_NATURAL_REFERENCE_SITE to the #254 site');
for(const [file,sha] of Object.entries({'browser.js':'96608605d086e8e7d9eb3d6ce2942181d5e902c1c7e49fe781aa45bc3902a045','viewer.js':'c5c6d0351d861c86d30afe5e357787b4ec18ee7f1998de10535e3d0ba3b8ce62'}))
 assert.equal(digest(await readFile(resolve(reference,file))),sha);
const bothSite=process.env.BDF_DOCX_BOTH_REFERENCE_SITE;
assert.ok(bothSite,'Set BDF_DOCX_BOTH_REFERENCE_SITE to the #255 site');
const previousWorker=await readFile(resolve(bothSite,'native_converter_worker.js'));
assert.equal(digest(previousWorker),'be22019d2a5e6314daf6d7cb646976b9b406fce9ff2dfdb3377ed6eca86f1dda');
for(const [file,sha] of Object.entries({'browser.js':'0c68222a4b6194b3271e7fab518a446a250512a18c0c8535730cc48720e1a1f2','render_worker.js':'97aece8088c06c3f1f3954851ef48650538d0f92d345ea73e3a3a22f4dccb2ef'}))
 assert.equal(digest(await readFile(resolve(bothSite,file))),sha);
const files={};
for(const key of ['pair','control','natural'])files[key]=await readFile(new URL(key+'.docx',import.meta.url));
files.excel=await readFile(resolve(site,'samples/basic.xlsx'));
let traced=await readFile(resolve(site,'native_converter_worker.js'),'utf8');
for(const [suffix,body] of [
 ['DocxPreview4page',"phase=index;trace('page',index);if(index===1&&selfFail())index=-1;"],
 ['DocxPreview12finish__both',"phase='finish';trace('finish');"],
 ['14DocxScrollLine',"trace('scroll-line');"],
 ['docx__render__scroll',"trace('scroll');if(globalThis.finishFault)throw Error('controlled scroll conversion failure');"],
 ['DocxPreview6finish',"phase='finish';trace('finish');"],
 ['open__docx__preview_2einner',"phase='open';trace('measure');"],
 ['16DocxTextDocument',"for(let p=0;p<param3.len;p++){const items=param3.buf[p].items;for(let i=0;i<items.len;i++)sourceItems.set(items.buf[i],[p,i]);}"],
 ['docx__preview__emit__line',"trace('source',[source.para,source.start,source.end]);"],
 ['12DocxLineItem',"trace('glyph',param1);"],
 ['docx__object',"trace('builder');"],
 ['docx__mark__line',"trace('line',next_first);"],
 ['ObjectBuilder4mark',"trace('mark');"],
 ['DocumentWriter9add__part',"trace('part',kind);"],
 ['docx__append__page__index',"trace('index');"],
 ['11DocxPreview',"globalThis.refs=[new WeakRef(this),new WeakRef(param0),new WeakRef(param1),new WeakRef(param3)];"],
]){
 const re=new RegExp('function \\w+'+suffix+'\\([^\\n]*?\\) \\{','g');
 assert.equal([...traced.matchAll(re)].length,1,suffix);traced=traced.replace(re,'$&'+body);
}
// Observe the source item at the actual text-placement instruction. This also
// detects a renderer that accidentally lays out a whole paragraph and discards
// the suffix after constructing it.
const placement=/^ *\w+\(current, new \w+12DocxLineItem\([^\n]*?, char_size, [^\n]+$/gm;
assert.equal([...traced.matchAll(placement)].length,1);
traced=traced.replace(placement,"if(phase!=='finish')trace('placed',sourceItems.get(item));$&");
const local=/const local = new \w+DocxTextDocument\([^;]+;/g;
assert.equal([...traced.matchAll(local)].length,1);
traced=traced.replace(local,'$& globalThis.pageRef=new WeakRef(local);');
traced=`const sourceItems=new WeakMap();let counter,phase,fault=false;function selfFail(){return fault}function trace(kind,value){if(counter)postMessage({trace:{at:Atomics.add(counter,0,1),phase,kind,value}})}
addEventListener('message',e=>{
 if(e.data.counter){counter=e.data.counter;e.stopImmediatePropagation()}
 if(e.data.finishFault){globalThis.finishFault=true;e.stopImmediatePropagation()}
 if(e.data.fault){fault=true;e.stopImmediatePropagation()}
 if(e.data.inspect){e.stopImmediatePropagation();gc();postMessage({live:globalThis.refs?.map(r=>!!r.deref()),temporary:!!globalThis.pageRef?.deref()})}
},true);\n`+traced;
const mime={'.html':'text/html','.js':'text/javascript','.wasm':'application/wasm','.css':'text/css'};
const server=createServer(async(req,res)=>{
 try{
  const [mode,...path]=new URL(req.url,'http://localhost').pathname.slice(1).split('/');
  const name=path.join('/')+(path.at(-1)?'':'index.html');
  const previousBatch=mode==='batch-reference'||mode==='batch-current-reference';
  const base=resolve(previousBatch?bothSite:mode==='old-new'?reference:site),file=resolve(base,name);
  assert.ok(file.startsWith(base+sep));
  let bytes;
  // Keep the historical app and archive check, then compare viewers with the same current export code.
  if(mode==='batch-current-reference'&&name==='export.js')bytes=await readFile(resolve(site,name));
  else if(name==='plain-candidate.js')bytes=await readFile(resolve(site,'native_converter_worker.js'));
  else if(name==='both-oracle.js'||(mode==='previous-worker'&&name==='native_converter_worker.js'))bytes=previousWorker;
  else if((mode==='previous-viewer'&&name==='browser.js')||(mode==='previous-renderer'&&name==='render_worker.js'))bytes=await readFile(resolve(bothSite,name));
  else if(name==='oracle.js')bytes=old;
  else if(name==='natural-oracle.js')bytes=fixedNatural;
  else if(name==='native_converter_worker.js')bytes=previousBatch?previousWorker:mode==='new-old'?old:traced;
  else if(mode==='old-library' && name==='browser.js')bytes=await readFile(resolve(reference,name));
  else if(name==='viewer.js'){
   const code=await readFile(file,'utf8');
   assert.ok(code.includes('options.onPreviewComplete = resolve;'));
   bytes=code.replace('options.onPreviewComplete = resolve;','options.onPreviewComplete = v=>{window.callbacks++;resolve(v)};').replace('const viewer = bdf_create_viewer','const viewer = window.testViewer = bdf_create_viewer');
  }else bytes=await readFile(file);
  res.writeHead(200,{'Content-Type':mime[extname(file)]??'application/octet-stream','Cross-Origin-Embedder-Policy':'require-corp','Cross-Origin-Opener-Policy':'same-origin'}).end(bytes);
 }catch{res.writeHead(404).end();}
});
await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
const origin='http://127.0.0.1:'+server.address().port;
let browser;
try{
 browser=await chromium.launch({args:['--js-flags=--expose-gc']});
 let referenceExports, referenceBatch;
 for(const mode of ['batch-reference','batch-current-reference','batch-candidate','new-new','new-old','old-library','old-new','previous-viewer','previous-worker','previous-renderer']){
  const page=await browser.newPage({viewport:{width:1280,height:1000}});
  await page.addInitScript(mode=>{
   window.events=[];window.calls=[];window.callbacks=0;window.done=0;window.adoptions=0;
   const counter=new Int32Array(new SharedArrayBuffer(4));window.tick=()=>Atomics.add(counter,0,1);
   window.Worker=class extends Worker{
    constructor(...args){
     super(...args);this.observed=String(args[0]).includes('native_converter_worker.js');
     if(this.observed)window.lastNativeWorker=this;
     if(this.observed && mode.startsWith('batch-'))this.addEventListener('message',e=>{
      if(!window.holdNextError || e.data.ok!==false)return;
      window.holdNextError=false;
      e.stopImmediatePropagation();
      window.releaseHeldError=()=>{
       delete window.releaseHeldError;
       this.dispatchEvent(new MessageEvent('message',{data:e.data}));
      };
     },true);
     if(this.observed&&mode!=='new-old'&&mode!=='previous-worker'&&mode!=='batch-reference'&&mode!=='batch-current-reference')super.postMessage({counter});
     if(this.observed)this.addEventListener('message',e=>{
      if(e.data.trace)events.push(e.data.trace);
      if((window.standard || window.naturalInput) && e.data.id===this.firstId && e.data.ok)window.firstReturned=true;
     });
    }
    postMessage(msg,...args){if(this.observed){
      if(msg.type==='page' && msg.index===0)this.firstId=msg.id;
      calls.push({type:msg.type,id:msg.stream,index:msg.index,at:Atomics.add(counter,0,1),
       progressive:msg.options?.progressivePreview,kinds:msg.options?.acceptedPreviewKinds});
     }return super.postMessage(msg,...args);}
   };
   const draw=CanvasRenderingContext2D.prototype.drawImage;
   CanvasRenderingContext2D.prototype.drawImage=function(...args){
    const result=draw.apply(this,args);
    const c=this.canvas,box=c.getBoundingClientRect();
    if((!window.naturalInput || window.firstReturned) && c.closest('#preview')&&c.width&&c.height&&box.width&&box.height){
     const d=this.getImageData(0,0,c.width,c.height).data;
     for(let y=0;y<c.height;y+=2)for(let x=0;x<c.width;x+=3){
      const i=4*(y*c.width+x);
      if(window.standard){
       if(!window.firstReturned||window.sawContent||d[i+3]!==255||Math.min(d[i],d[i+1],d[i+2])>=160)continue;
      }else if(d[i]!==213||d[i+1]!==57||d[i+2]!==40)continue;
      const px=box.left+(x+.5)*box.width/c.width,py=box.top+(y+.5)*box.height/c.height;
      if(document.elementsFromPoint(px,py).includes(c)){
       if(window.standard)window.sawContent=true;
       events.push({kind:window.standard?'content':'red',at:Atomics.add(counter,0,1),x,y,rgb:[...d.slice(i,i+3)]});return result;
      }
     }
    }
    return result;
   };
   const dispatch=EventTarget.prototype.dispatchEvent;
   EventTarget.prototype.dispatchEvent=function(e){
    if(e.type==='conversiondone')window.done++;
    if(e.type==='bdf:document'&&e.detail?.name)window.adoptions++;
    return dispatch.call(this,e);
   };
  },mode);
  page.on('pageerror',e=>console.error('pageerror',e.message));
  await page.goto(origin+'/'+mode+'/viewer/?file=upstream-demo.bdf');
  await page.waitForFunction(()=>document.querySelector('#download')?.download==='upstream-demo.bdf');
  if(mode.startsWith('batch-')){
   const basic=await readFile(resolve(site,'samples/basic.docx'));
   const exports=await checkBatchExports(page,{
    table:await readFile(new URL('batch-table.docx',import.meta.url)),
    invalid:await readFile(new URL('malformed.docx',import.meta.url)),
    basic,
    encrypted:await readFile(resolve(site,'samples/pdf-encrypted.pdf')),
   },mode==='batch-candidate',mode==='batch-reference');
   if(mode==='batch-reference'){
    assert.equal(digest(exports.basic),'1b02f161e5b3174415b401520eb826496f21198936e9cb850b92f34e859fd7c0');
   }else{
    const input=[...basic], candidate=mode==='batch-candidate';
    const batch=await page.evaluate(async ({input,mode,candidate})=>{
     const {bdf_create_native_converter}=await import('/'+mode+'/browser.js');
     const worker=bdf_create_native_converter('/'+mode+'/'+(candidate?'plain-candidate.js':'native_converter_worker.js'));
     try {
      await worker.ready;
      const {bdf,warnings}=await worker.convert(Uint8Array.from(input),{name:'basic.docx'});
      return {bytes:[...new Uint8Array(bdf)],warnings};
     } finally {worker.terminate();}
    },{input,mode,candidate});
    assert.deepEqual(exports.basic,Buffer.from(batch.bytes),'saved basic.bdf must be the same-worker batch bytes');
    if(candidate){
     assert.equal(exports.values[1][0],referenceExports.values[1][0]);
     const exceptBasic=({values})=>values.filter((_,i)=>i!==1);
     assert.deepEqual(exceptBasic(exports),exceptBasic(referenceExports));
     assert.deepEqual(batch.warnings,referenceBatch.warnings);
     await checkBasicInlineRasterDelta(referenceExports.basic,exports.basic);
     console.log('PASS current Word download equals same-head batch; only the verified basic.docx inline-image geometry and physical table structure changed');
    }else{
     referenceExports=exports;
     referenceBatch=batch;
    }
   }
   await page.close();continue;
  }
  if(mode.startsWith('previous-')){
   const f=await readFile(new URL('pair.docx',import.meta.url));
   await page.locator('#file').setInputFiles({name:'ordinary.docx',mimeType:'application/octet-stream',buffer:f});
   const prompt=page.getByRole('button',{name:'フォントなしで続ける'});
   await Promise.race([prompt.waitFor({state:'visible'}),page.waitForFunction(()=>document.querySelector('#download').download==='ordinary.bdf')]);
   if(await prompt.isVisible()) await prompt.click();
   await page.waitForFunction(()=>!document.querySelector('#file').disabled && document.querySelector('#download').download==='ordinary.bdf');
   const state=await page.evaluate(()=>({views:testViewer.document.views.map(v=>v.id),calls:calls.map(c=>c.type),done}));
   assert.deepEqual(state.views,['pages','scroll']);assert.equal(state.done,0);
   assert.ok(!state.calls.includes('page')&&!state.calls.includes('finish')&&state.calls.includes('convert'));
   const [file]=await Promise.all([page.waitForEvent('download'),page.locator('#download').evaluate(e=>e.click())]);
   assert.equal(digest(await readFile(await file.path())),'ddaddc4aad692e76206c0c4cc872a34cf78bebcf90ba46bad9c29c8c20aa81c2');
   console.log('PASS',mode,'unchecked legacy both with one saved BDF',state.calls);
   await page.close();continue;
  }
  if(mode==='new-new'){await checkNatural(page,true);await checkDefaultControls(page,files.pair,files.excel);}
  if(mode!=='old-new')await page.locator('#word-pages').check();
  const cases=[['pair','renamed.pdf'],['excel','renamed.docx']];
  const off=new Map();
  if(mode==='new-old'){
   for(const [key,name] of [['excel','normal.xlsx'],['pdf','normal.pdf']])
    for(const checked of [false,true])cases.push([key,name,checked]);
  }
  for(const [key,name,checked] of cases){
   const standard=checked!==undefined;
   if(standard)await page.locator('#word-pages').setChecked(checked);
   await page.evaluate(standard=>{
    window.standard=standard;window.firstReturned=false;window.sawContent=false;
    window.events=[];window.calls=[];window.callbacks=0;window.done=0;window.adoptions=0;
   },standard);
   await page.locator('#preview').scrollIntoViewIfNeeded();
   await page.locator('#file').setInputFiles({name,mimeType:'application/octet-stream',buffer:key==='pdf'?await readFile(resolve(site,'samples/demo.pdf')):files[key]});
   const prompt=page.getByRole('button',{name:'フォントなしで続ける'});
   await Promise.race([prompt.waitFor({state:'visible'}),page.waitForFunction(()=>!document.querySelector('#file').disabled)]);
   if(await prompt.isVisible())await prompt.click();
   await page.waitForFunction(name=>!document.querySelector('#file').disabled&&((window.adoptions===1&&document.querySelector('#document-name').textContent===name)||document.querySelector('#status').classList.contains('error')),name,{timeout:12000}).catch(async error=>{console.log(await page.evaluate(()=>({status:document.querySelector('#status').textContent,calls,events:events.slice(-30),canvas:document.querySelector('#preview canvas')?.dataset.loaded,frame:document.querySelector('#preview canvas')?.getBoundingClientRect().toJSON()})));throw error;});
   assert.ok(!(await page.locator('#status').getAttribute('class')).includes('error'),await page.locator('#status').innerText());
   let saves=0;const onDownload=()=>saves++;page.on('download',onDownload);
   const [saved]=await Promise.all([page.waitForEvent('download'),page.locator('#download').evaluate(e=>e.click())]);
   const hash=digest(await readFile(await saved.path()));
   const expected=key==='pdf'?'ce1db20c4258ababe19420dfb83dcacfa8d65e0756deaa9d03ec56434bc15fec':key==='excel'?'ad9ebd75e0bf1267584cfe579f48e7a3c49bde5d8a5b550fd0932239a2ad83e0':mode==='old-new'?'ddaddc4aad692e76206c0c4cc872a34cf78bebcf90ba46bad9c29c8c20aa81c2':'db34aa47a425d9f46cc66273b1891d65b6190895666e16fd1824332e8e50716e';
   page.off('download',onDownload);assert.equal(saves,1);assert.equal(hash,expected);
   const state=await page.evaluate(()=>({events,calls,callbacks,done,adoptions}));
   const notifications=mode==='old-new'&&key==='excel'?0:1;
   assert.deepEqual([state.callbacks,state.done,state.adoptions],[notifications,notifications,1]);
   if(mode==='new-new'&&key==='pair'){
    const red=state.events.find(e=>e.kind==='red');
    const second=state.events.filter(e=>e.phase===1||e.kind==='line'&&e.value===83);
    assert.ok(red&&second.every(e=>e.at>red.at),JSON.stringify(state));
    for(const kind of ['page','builder','line','mark','part','index'])
      assert.ok(second.some(e=>e.kind===kind),'missing second-page '+kind);
    assert.ok(!state.events.some(e=>e.phase==='open'&&['glyph','mark','part','index','builder'].includes(e.kind)));
    const glyphs=state.events.filter(e=>e.kind==='glyph');
    assert.ok(glyphs.some(e=>e.phase===0 && e.at<red.at));
    // B occurs only in the second paragraph, including in untagged prepasses.
    assert.ok(glyphs.some(e=>e.phase===1 && e.value==='B'));
    assert.ok(glyphs.filter(e=>e.value==='B'||e.phase===1).every(e=>e.at>red.at));
    console.log('PASS no open glyphs; red',red.at,'before second glyph',glyphs.find(e=>e.phase===1).at);
    console.log('PASS canvas',red,'before second page',second[0],second.find(e=>e.kind==='mark'),second.find(e=>e.kind==='part'),second.find(e=>e.kind==='index'));
   }
   if(mode==='new-new'&&key==='pair'){
    await page.locator('#next').click();
    await page.waitForFunction(()=>{
     const c=document.querySelector('#preview [data-bdf-page="1"] canvas[data-loaded="ready"]');
     if(!c?.width)return false;
     const d=c.getContext('2d').getImageData(0,0,c.width,c.height).data;
     for(let i=0;i<d.length;i+=4)if(d[i]===25&&d[i+1]===66&&d[i+2]===205)return true;
     return false;
    });
    assert.equal(await page.evaluate(async()=> (await window.testViewer.find('SECOND BETA')).total),1);
    console.log('PASS next page visible with blue content and one final search hit');
   }
   if(standard){
    const ink=state.events.find(e=>e.kind==='content');
    const next=state.calls.find(c=>c.type==='page'&&c.index===1);
    assert.ok(ink&&next&&ink.at<next.at,JSON.stringify(state));
    const labels=state.calls.map(c=>c.type);
    assert.ok(labels[0]==='open'&&labels.includes('finish')&&labels.at(-1)==='close');
    assert.equal(state.calls[0].progressive,true);
    assert.deepEqual(state.calls[0].kinds,['sheetViews']);
    const signature={labels,point:[ink.x,ink.y,...ink.rgb],hash};
    if(checked)assert.deepEqual(signature,off.get(key));else off.set(key,signature);
    console.log('PASS',name,'Word pages',checked,'ink',ink.at,ink.rgb,'before page(1)',next.at,'pages',labels.filter(x=>x==='page').length);
   }else if(mode==='new-old')assert.deepEqual(state.calls.map(c=>c.type),key==='pair'?['open','close','convert']:['open']);
   console.log('PASS',mode,name,hash,'callbacks/events/adoptions',state.callbacks,state.done,state.adoptions);
  }
  if(mode==='new-new'){await checkNatural(page);await page.locator('#word-pages').uncheck();await hiddenFailure(page);await direct(page);await lifetime(page);}
  await page.close();
 }
}finally{await browser?.close();await new Promise(resolve=>server.close(resolve));}

async function hiddenFailure(page){
 // Wait for the actual ready canvas while hidden. The following worker failure
 // is injected only after recording the pending generation and its page reads.
 await page.evaluate(()=>{
  window.events=[];window.calls=[];window.done=0;window.callbacks=0;
  document.querySelector('#preview').style.visibility='hidden';
 });
 await page.locator('#file').setInputFiles({name:'later-failure.pdf',mimeType:'application/octet-stream',buffer:await readFile(new URL('prose.docx',import.meta.url))});
 const prompt=page.getByRole('button',{name:'フォントなしで続ける'});
 await Promise.race([prompt.waitFor({state:'visible'}),page.waitForFunction(()=>calls.some(c=>c.type==='page'))]);
 if(await prompt.isVisible())await prompt.click();
 await page.waitForFunction(()=>events.some(e=>e.phase===0&&e.kind==='index')&&
  document.querySelector('#preview [data-bdf-page="0"] canvas[data-loaded="ready"]'));
 await page.evaluate(()=>new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve))));
 assert.deepEqual(await page.evaluate(()=>calls.filter(c=>c.type==='page').map(c=>c.index)),[0]);
 await page.evaluate(()=>{
  lastNativeWorker.postMessage({fault:true});
  document.querySelector('#preview').style.visibility='';
  document.querySelector('#preview').scrollIntoView({block:'center'});
 });
 await page.waitForFunction(()=>document.querySelector('#status').classList.contains('error'));
 assert.equal(await page.locator('#download').isHidden(),true);
 assert.deepEqual(await page.evaluate(()=>[done,callbacks]),[0,0]);
 console.log('PASS hidden first page held second request; late page failure suppressed completion and download');
}

async function direct(page){
 const matrix=await page.evaluate(async files=>{
  const result={};
  for(const [key,bytes] of Object.entries(files)){
   if(key==='excel')continue;
   for(const [view,opts] of Object.entries({pages:{params:{views:'pages'}},both:{},scroll:{params:{views:'scroll'}},selection:{params:{views:'pages'},pages:'2'}})){
    const ask=w=>(type,payload={})=>new Promise((yes,no)=>{w.onmessage=e=>{if('ok' in e.data)yes(e.data)};w.onerror=e=>no(Error(e.message));w.postMessage({id:1,type,...payload})});
    const w=new Worker('../native_converter_worker.js'),ref=new Worker('../oracle.js');
    const a=ask(w),b=ask(ref);
    const norm=r=>({...r,bdf:[...r.bdf]});
    try{
     await a('init');await b('init');
     const defaults={data:bytes,options:{name:'word.docx',...opts}};
     const oracle=await b('convert',defaults);
     if(!oracle.ok)throw Error(oracle.error);
     const original=norm(oracle.result);
     if(key==='natural'&&view==='pages'&&!original.summary.startsWith('2 page(s)'))throw Error('expected two natural pages: '+original.summary);
     const baseline=await b('open',defaults),legacy=await a('open',defaults);
     if(JSON.stringify(norm(legacy.result))!==JSON.stringify(norm(baseline.result)))throw Error('legacy open mismatch');
     if(legacy.result.stream!=null)await a('close',{stream:legacy.result.stream});
     const args={data:bytes,options:{...defaults.options,docxPreview:{view:'pages'},progressivePreview:true,acceptedPreviewKinds:['docxPages']}};
     if(view==='pages')delete args.options.params;
     if(view==='both')delete args.options.docxPreview;
     const plans=view==='pages'?[[],[0],[1,0,1]]:[[]];
     for(const indices of plans){
      const open=await a('open',args);
      if(!open.ok)throw Error(open.error);
      const {stream,previewKind}=open.result;
      if((previewKind==='docxPages')!==(view==='pages'))throw Error('unexpected eligibility '+key+' '+view+' '+JSON.stringify(Object.keys(open.result)));
      const parts=[];
      for(const index of indices){const r=await a('page',{stream,index});if(!r.ok)throw Error(r.error);parts.push(norm(r.result).bdf);}
      const final=stream!=null?(await a('finish',{stream})).result:open.result;
      if(JSON.stringify([...final.bdf])!==JSON.stringify(original.bdf)||final.summary!==original.summary||JSON.stringify(final.warnings)!==JSON.stringify(original.warnings))throw Error('completion mismatch');
      if(stream!=null){await a('close',{stream});const late=await a('page',{stream,index:0});if(late.ok)throw Error('closed stream responded');}
      if(indices.length===3)result[key]=parts;
     }
    }finally{w.terminate();ref.terminate();}
   }
  }
  return result;
 },Object.fromEntries(Object.entries(files).map(([k,v])=>[k,[...v]])));
 for(const [key,parts] of Object.entries(matrix)){
  assert.deepEqual(parts[0],parts[2]);
  for(const [i,bytes] of parts.entries()){
   const doc=await BdfDocument.open(new BufferSource(Uint8Array.from(bytes)));
   const view=doc.manifest.views[0];assert.equal(view.pages.length,1);
   const runs=decodeTextIndex(await doc.part(view.textIndex));
   assert.ok(runs.every(r=>r.a===0));assert.ok(runs.map(r=>r.text).join('').includes(i===1?'FIRST ALPHA':'SECOND BETA'));
  }
  console.log('PASS',key,'standalone page IDX and duplicate; eager/final, reverse/close and selection');
 }
}


async function lifetime(page){
 const result=await page.evaluate(async inputs=>{
  const {bdf_create_native_converter}=await import('../browser.js');
  const current=bdf_create_native_converter('../native_converter_worker.js');
  const old=bdf_create_native_converter('../oracle.js');
  const replacement=bdf_create_native_converter('../native_converter_worker.js');
  await Promise.all([current.ready,old.ready,replacement.ready]);
  const data=Uint8Array.from(inputs.pair),natural=Uint8Array.from(inputs.natural);
  const options={name:'renamed.pdf',progressivePreview:true,docxPreview:{view:'pages'}};
  const wire={...options,acceptedPreviewKinds:['docxPages']};
  const inspect=()=>new Promise(ok=>{
   function read({data}){if('live' in data){current.worker.removeEventListener('message',read);ok(data);}}
   current.worker.addEventListener('message',read);current.worker.postMessage({inspect:true});
  });
  const check=(v,msg)=>{if(!v)throw Error(msg);};
  try{
   for(const end of ['finish','close','failure']){
    const {stream}=await current.open(end==='finish'?data:natural,wire);
    check((await inspect()).live.every(Boolean),'live session');
    const parts=await Promise.all([current.page(stream,1),current.page(stream,0),current.page(stream,1)]);
    check(parts[0].bdf.every((v,i)=>v===parts[2].bdf[i]),'overlapping duplicate');
    check(!(await inspect()).temporary,'temporary page retained');
    if(end==='failure'){
     current.worker.postMessage({fault:true});
     const [bad]=await Promise.allSettled([current.page(stream,1)]);
     check(bad.status==='rejected','page failure');
    }else await current[end](stream);
    check((await inspect()).live.every(v=>!v),'retained after '+end);
    await current.close(stream);
   }
   // Hold a completed legacy open at its owner boundary while another converter
   // with an independent ID namespace opens the replacement document.
   let started,release,closes=0,replays=0,oldDone=0,newDone=0;
   const opening=new Promise(ok=>started=ok),gate=new Promise(ok=>release=ok);
   const proxy={...old,open:async(...args)=>{const r=await old.open(...args);started(r.stream);await gate;return r;},
    close:async id=>{closes++;await old.close(id);},convert:(...args)=>{replays++;return old.convert(...args);}};
   const pending=window.testViewer.openFile(proxy,data,{...options,onPreviewComplete:()=>oldDone++}).catch(()=>{});
   const abandoned=await opening;
   let replacementId;
   const next={...replacement,open:async(...args)=>{const r=await replacement.open(...args);replacementId=r.stream;return r;}};
   let completed,failed;
   const done=new Promise((yes,no)=>{completed=yes;failed=no});
   await window.testViewer.openFile(next,natural,{...options,name:'replacement.docx',onPreviewComplete:()=>{newDone++;completed()},onPreviewFailure:failed});
   check(abandoned===replacementId,'independent streams must reuse ID');
   release();await pending;await done;
   const [late]=await Promise.allSettled([old.page(abandoned,0)]);
   check(closes===1&&replays===0&&oldDone===0&&newDone===1&&late.status==='rejected','superseded private open '+JSON.stringify({closes,replays,oldDone,newDone,late:late.status}));
   return {closes,replays,oldDone,newDone};
  }finally{current.terminate();old.terminate();replacement.terminate();}
 },{pair:[...files.pair],natural:[...files.natural]});
 console.log('PASS finish/close/page failure GC, overlapping pages, abandoned legacy stream',result);
}
