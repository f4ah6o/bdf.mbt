import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import { extname, resolve, sep } from 'node:path';
import { chromium } from 'playwright';
import { BdfDocument, BufferSource } from '@bdfkit/core';
import { fixtures } from './fixtures.mjs';

const root = resolve('_build/pages');
const candidate = await readFile(resolve(root,'native_converter_worker.js'),'utf8');
assert.ok(process.env.BDF_XDW_REFERENCE_WORKER, 'supply the release Worker from caad48cc');
const reference = await readFile(process.env.BDF_XDW_REFERENCE_WORKER);
assert.equal(createHash('sha256').update(reference).digest('hex'),
  '5a7a0b787c8f9593a5876ae0706d90cb4dea127713b25900c745d4624442eea5');

let traced = candidate;
function hook(pattern, addition) {
  assert.equal([...traced.matchAll(pattern)].length,1,String(pattern));
  traced = traced.replace(pattern,'$&'+addition);
}
hook(/function \w+xdw10XdwSession\(param0, param1, param2, param3, param4\) \{/g,
  "globalThis.refs={input:new WeakRef(param0.b),outer:new WeakRef(param1),writer:new WeakRef(param3.writer)};");
hook(/const span = [\w$]+\.buf\[i\];(?=\s+const \w+\$\d+ = \w+xdw__records__range\(self.properties)/g,
  "globalThis.xpage=i;mark('resolve');");
hook(/const pl = j;/g,"mark('placement');");
hook(/function \w+xdw10xdw__utf16\(v\) \{/g,"mark('annotation');");
hook(/function \w+xdw15lzh__decompress\(src, out_len, limits\) \{/g,
  "mark(new Error().stack.includes('XdwContainer10properties (')?'outer':'inner');");
hook(/function \w+xdw10XdwDrawing\(param0, param1, param2\) \{/g,
  "if(globalThis.refs)refs.drawing=new WeakRef(param2);");
traced = `function mark(kind){postMessage({kind,page:globalThis.xpage,at:Atomics.add(globalThis.counter,0,1)})}
addEventListener('message',e=>{if(e.data?.xdwCounter){e.stopImmediatePropagation();globalThis.counter=e.data.xdwCounter}},true);
addEventListener('message',e=>{if(e.data?.inspect){e.stopImmediatePropagation();gc();
 postMessage({inspection:Object.fromEntries(Object.entries(globalThis.refs??{}).map(([k,v])=>[k,!!v.deref()]))})}},true);
`+traced;
const mime={'.html':'text/html','.js':'text/javascript','.css':'text/css','.wasm':'application/wasm'};
const server=createServer(async(req,res)=>{
  try{
    const path=new URL(req.url,'http://localhost').pathname;
    const file=resolve(root,'.'+path+(path.endsWith('/')?'index.html':''));
    assert.ok(file.startsWith(root+sep));
    const body=path==='/native_converter_worker.js'?traced:path==='/batch.js'?reference:await readFile(file);
    res.setHeader('Cross-Origin-Opener-Policy','same-origin');
    res.setHeader('Cross-Origin-Embedder-Policy','require-corp');
    res.setHeader('Content-Type',mime[extname(file)]??'application/octet-stream');
    res.end(body);
  }catch{res.writeHead(404).end();}
});
await new Promise((ok,fail)=>server.once('error',fail).listen(0,'127.0.0.1',ok));
let browser;
try {
  browser=await chromium.launch({args:['--js-flags=--expose-gc'],executablePath:process.env.BDF_CHROMIUM});
  const page=await browser.newPage();
  await page.addInitScript(()=>{
    window.trace=[];
    const counter=new Int32Array(new SharedArrayBuffer(4));
    window.completed=0;
    const dispatch=EventTarget.prototype.dispatchEvent;
    EventTarget.prototype.dispatchEvent=function(event){
      if(event.type==='conversiondone')window.completed++;
      return dispatch.call(this,event);
    };
    const NativeWorker=window.Worker;
    window.Worker=class extends NativeWorker {
      constructor(...args){super(...args);
        if(String(args[0]).includes('native_converter_worker.js'))this.postMessage({xdwCounter:counter});
        this.addEventListener('message',({data})=>{
        if(data.kind)trace.push(data);
        if(data.result?.provisional){
          window.sessionWorker=this;window.streamId=data.result.stream;
          trace.push({kind:'outline',at:Atomics.add(counter,0,1)});
        }
      });}
    };
    const draw=CanvasRenderingContext2D.prototype.drawImage;
    CanvasRenderingContext2D.prototype.drawImage=function(...args){
      const result=draw.apply(this,args);
      const frame=this.canvas.closest('[data-bdf-page]');
      if(frame && this.canvas.closest('[data-bdf-preview-pending]')){
        const rgb=(x,y)=>[...this.getImageData(Math.floor(x*this.canvas.width),Math.floor(y*this.canvas.height),1,1).data].join(',');
        if(window.testBinder && frame.dataset.bdfPage==='0'){
          const w=this.canvas.width,h=this.canvas.height;
          const pixels=this.getImageData(1,1,w-2,h-2).data;
          let dark=0;
          for(let i=0;i<pixels.length;i+=4){
            if(pixels[i+3]>240 && pixels[i]<60 && pixels[i+1]<60 && pixels[i+2]<60)dark++;
          }
          if(dark>0)trace.push({kind:'rectangle',at:Atomics.add(counter,0,1),dark});
        }
        const four=[[.25,.25],[.75,.25],[.25,.75],[.75,.75]].map(([x,y])=>rgb(x,y)).join('/');
        if(four==='0,0,255,255/255,255,0,255/255,0,0,255/0,255,0,255'){
          trace.push({kind:'four-color',page:Number(frame.dataset.bdfPage),at:Atomics.add(counter,0,1)});
          if(window.replacement){
            const dt=new DataTransfer();dt.items.add(window.replacement);window.replacement=null;
            document.dispatchEvent(new DragEvent('drop',{dataTransfer:dt,bubbles:true}));
          }
        }
      }
      return result;
    };
  });
  await page.goto('http://127.0.0.1:'+server.address().port+'/viewer/?file=upstream-demo.bdf');
  await page.waitForFunction(()=>document.querySelector('#download')?.download==='upstream-demo.bdf');
  async function upload(name,bytes,first=false,finalName=name){
    await page.evaluate(()=>{window.trace=[];});
    await page.locator('#file').setInputFiles({name,mimeType:'application/octet-stream',buffer:Buffer.from(bytes)});
    if(first)await page.getByRole('button',{name:'フォントなしで続ける'}).click();
    await page.waitForFunction(({name,finalName})=>{
      if(document.querySelector('#file').disabled)return false;
      const status=document.querySelector('#status'),download=document.querySelector('#download');
      return (status.classList.contains('error') && status.textContent.includes(name)) ||
        (!download.hidden && download.download===finalName.replace(/\.[^.]+$/,'.bdf'));
    },{name,finalName});
  }
  for(const [key,name] of [['annotated','notes.xdw'],['bad','broken.xdw']]){
    await upload(name,fixtures[key],key==='annotated');
    const events=await page.evaluate(()=>trace);
    const paint=events.find(e=>e.kind==='four-color' && e.page===0);
    assert.ok(paint,JSON.stringify(events));
    const outline=events.find(e=>e.kind==='outline');
    const firstResolve=events.find(e=>e.kind==='resolve');
    assert.ok(events.find(e=>e.kind==='outer') && outline && firstResolve);
    assert.ok(events.indexOf(outline)<events.indexOf(firstResolve));
    assert.ok(events.filter(e=>['resolve','inner','placement','annotation'].includes(e.kind)&&e.page===1)
      .every(e=>e.at>paint.at),JSON.stringify(events));
    for(const kind of key==='bad'?['resolve','inner','placement']:['resolve','inner','placement','annotation']){
      assert.ok(events.some(e=>e.kind===kind&&e.page===1),kind);
    }
    if(key==='bad'){
      assert.match(await page.locator('#status').innerText(),/empty LZH block/);
      assert.ok(await page.locator('#download').isHidden());
      const released=await page.evaluate(()=>new Promise(resolve=>{
        const worker=window.sessionWorker;
        const listener=({data})=>{
          if(data.id!==800000)return;
          worker.removeEventListener('message',listener);resolve(data);
        };
        worker.addEventListener('message',listener);
        worker.postMessage({id:800000,type:'page',stream:window.streamId,index:0});
      }));
      assert.equal(released.ok,false);assert.match(released.error,/no conversion/);
    }else{
      assert.equal(await page.locator('#download').getAttribute('download'),'notes.bdf');
      await page.locator('[data-bdf-page="1"]').scrollIntoViewIfNeeded();
      await page.waitForSelector('[data-bdf-page="1"] canvas[data-loaded="ready"]');
      await page.fill('#search','Second note');
      await page.click('#search-form button[type="submit"]');
      await page.waitForFunction(()=>document.querySelector('#search-status').textContent.includes('1 / 1'));
    }
    console.log(name,events.map(e=>[e.kind,e.page,e.at]));
  }
  await page.evaluate(()=>{window.testBinder=true;});
  await upload('ordered.xbd',fixtures.binder);
  const binderEvents=await page.evaluate(()=>{window.testBinder=false;return trace;});
  const rectangle=binderEvents.find(e=>e.kind==='rectangle');
  assert.ok(rectangle,JSON.stringify(binderEvents));
  const second=binderEvents.filter(e=>e.page===1 && ['resolve','placement','inner'].includes(e.kind));
  assert.equal(new Set(second.map(e=>e.kind)).size,3);
  assert.ok(second.every(e=>e.at>rectangle.at));
  console.log('ordered.xbd: first vector ink',rectangle,'before second scan',second);
  await page.evaluate(data=>{window.replacement=new File([Uint8Array.from(data)],'replacement.xbd');},[...fixtures.binder]);
  const before=await page.evaluate(()=>window.completed);
  await upload('superseded.xdw',fixtures.mixed,false,'replacement.xbd');
  await page.waitForFunction(()=>document.querySelector('#download').download==='replacement.bdf' && !document.querySelector('#download').hidden);
  assert.equal(await page.evaluate(()=>window.completed),before+1);
  for(const [file,name] of [['basic.docx','word.xdw'],['upstream-demo.pdf','pdf.xbd'],['basic.pptx','slides.xdw']]){
    await upload(name,await readFile(resolve(root,'samples',file)));
    assert.equal(await page.locator('#download').getAttribute('download'),name.replace(/\.[^.]+$/,'.bdf'));
  }
  await upload('mixed.pdf',fixtures.mixed);
  assert.equal(await page.locator('#download').getAttribute('download'),'mixed.bdf');

  const payload=Object.fromEntries(Object.entries(fixtures).map(([k,v])=>[k,[...v]]));
  const result=await page.evaluate(async inputs=>{
    const {bdf_create_native_converter}=await import('/browser.js');
    const current=bdf_create_native_converter('/native_converter_worker.js');
    const previous=bdf_create_native_converter('/batch.js');
    const check=(ok,why)=>{if(!ok)throw Error(why);};
    const same=(a,b)=>a.bdf.length===b.bdf.length&&a.bdf.every((v,i)=>v===b.bdf[i])&&
      ['format','summary','warnings','protected'].every(k=>JSON.stringify(a[k])===JSON.stringify(b[k]));
    async function rejected(p,message){try{await p;}catch(e){check(e.message.includes(message),e.message);return;}throw Error('missing rejection: '+message);}
    async function inspect(){
      const worker=current.worker;
      return new Promise(resolve=>{
        const listener=({data})=>{if(data.inspection){worker.removeEventListener('message',listener);resolve(data.inspection);}};
        worker.addEventListener('message',listener);worker.postMessage({inspect:true});
      });
    }
    const singles=[];
    try{
      await Promise.all([current.ready,previous.ready]);
      check(current.progressiveXdw&&!previous.progressiveXdw,'capability');
      for(const key of ['mixed','binder','annotated','warning','empty']){
        const data=Uint8Array.from(inputs[key]);
        const opts={name:key+(key==='binder'?'.xbd':'.xdw')};
        const batch=await previous.convert(data,opts);
        if(key==='warning')check(batch.warnings.length>0,'nonempty warning');
        const opted={...opts,progressivePreview:true};
        check(same(await current.convert(data,opted),batch),'batch '+key);
        for(const options of [opts,{...opted,pages:'2'},{...opted,view:'sheet'},{...opted,params:{views:'flow'}}]){
          const old=await previous.open(data,options),now=await current.open(data,options);
          check(old.pages===0 && now.pages===0 && !('stream' in now) && same(now,old),'legacy '+key);
        }
        if(key==='empty'){
          const opened=await current.open(data,opted);
          check(!('stream' in opened) && !opened.provisional && same(opened,batch),'empty');continue;
        }
        for(const order of [[],[0],[1,0,1]]){
          const opened=await current.open(data,opted);
          check(opened.provisional && opened.format==='xdw' && opened.pages>=2 && !opened.warnings.length && !opened.summary,'outline');
          const parts=await Promise.all(order.map(i=>current.page(opened.stream,i)));
          if(order.length===3){
            check(same(parts[0],parts[2]),'duplicate');singles.push([key,[...parts[0].bdf],[...batch.bdf]]);
            const live=await inspect();check(live.input && live.outer && live.writer && live.drawing===false,'live '+JSON.stringify(live));
          }
          check(same(await current.finish(opened.stream),batch),'finish '+key+'/'+order);
          await rejected(current.page(opened.stream,0),'no conversion');
          check(Object.values(await inspect()).every(v=>!v),'finish retained data');
        }
        const closed=await current.open(data,opted);
        await rejected(current.page(closed.stream,-1),'invalid XDW page index');
        await current.page(closed.stream,0);await current.close(closed.stream);await current.close(closed.stream);
        await rejected(current.finish(closed.stream),'no conversion');
        check(Object.values(await inspect()).every(v=>!v),'close retained data');
      }
      const annotated=Uint8Array.from(inputs.annotated);
      for(const value of [true,0,'yes','off']){
        const options={params:{include_hidden:value},progressivePreview:true};
        const opened=await current.open(annotated,options);
        check(same(await current.finish(opened.stream),await previous.convert(annotated,options)),'include_hidden '+value);
      }
      const older=await current.open(annotated,{progressivePreview:true});
      const newer=await current.open(Uint8Array.from(inputs.binder),{progressivePreview:true});
      await Promise.all([current.page(older.stream,1),current.page(newer.stream,0)]);
      await current.close(older.stream);
      check(same(await current.finish(newer.stream),await previous.convert(Uint8Array.from(inputs.binder))),'concurrent streams');
      const nested=Uint8Array.from(inputs.nested);
      const nestedResult=await current.open(nested,{progressivePreview:true});
      check(!('stream' in nestedResult) && same(nestedResult,await previous.convert(nested)),'nested fallback');
      for(const [key,reason] of [['protected','XdwProtected'],['oversized','XdwTooLarge'],['manyPages','maxPages 20000']]){
        const data=Uint8Array.from(inputs[key]);
        await rejected(current.open(data,{progressivePreview:true}),reason);
        await rejected(previous.open(data),reason);
      }
      const invalid=Uint8Array.from(inputs.unusedInvalid);
      const unused=await current.open(invalid,{progressivePreview:true});
      await current.page(unused.stream,0);
      await rejected(current.finish(unused.stream),'no entry at');
      await rejected(previous.open(invalid),'no entry at');
      const bad=Uint8Array.from(inputs.bad);
      for(const action of ['page','finish']){
        const opened=await current.open(bad,{progressivePreview:true});
        await current.page(opened.stream,0);
        await rejected(action==='page'?current.page(opened.stream,1):current.finish(opened.stream),'empty LZH block');
        await rejected(current.page(opened.stream,0),'no conversion');
        check(Object.values(await inspect()).every(v=>!v),'failure retained data');
      }
      await rejected(current.open(Uint8Array.from(inputs.mixed),{progressivePreview:true,params:{include_hidden:'invalid'}}),'include_hidden');
      return singles;
    }finally{current.terminate();previous.terminate();}
  },payload);
  for(const [key,p,b] of result){
    const single=await BdfDocument.open(new BufferSource(Uint8Array.from(p)));
    const whole=await BdfDocument.open(new BufferSource(Uint8Array.from(b)));
    assert.deepEqual(single.manifest.views[0].pages,[whole.manifest.views[0].pages[1]]);
    for(const part of single.manifest.parts)assert.deepEqual(await single.part(part.h),await whole.part(part.h));
    if(key==='binder')assert.deepEqual(whole.manifest.views[0].pages.map(p=>Math.round(p.w*2540/72)),[3600,2800,4400]);
  }
  console.log('PASS: XDW/XBD canvas order, late failure, canonical output, selection fallback, replacement and resource lifetimes');
}finally{await browser?.close();await new Promise(ok=>server.close(ok));}
