import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {readFile} from 'node:fs/promises';
import {createServer} from 'node:http';
import {extname,resolve,sep} from 'node:path';
import {chromium} from 'playwright';
import {PNG} from 'pngjs';
import {BufferSource,BdfDocument} from '@bdfkit/core';

import {controls,verifyNotes} from './notes-test.mjs';

const root=resolve('_build/pages'), old=process.env.BDF_XLSX_REFERENCE_SITE;
assert.ok(old,'Set BDF_XLSX_REFERENCE_SITE to the built site from 71f8098');
const sha=data=>createHash('sha256').update(data).digest('hex');
for(const [name,digest] of Object.entries({
  'native_converter_worker.js':'3b36e12fcb9d2197a41afb8fce334a4f515ea3aa5ba7d90632b094629bfea078',
  'viewer.js':'f4e14ef11f93d4a3c385f8ef094e56ab9b92b0f75100679f88f9afef7048a2ad',
  'browser.js':'bdf3d0e937d43ec1dc5e3af47f73cc65ff7246e0508ab24ec6a9a7781221e3ce',
}))assert.equal(sha(await readFile(resolve(old,name))),digest,name);
const fixed=process.env.BDF_XLSX_NOTES_REFERENCE_SITE;
assert.ok(fixed,'Set BDF_XLSX_NOTES_REFERENCE_SITE to the built site from #252');
for(const [name,digest] of Object.entries({
  'native_converter_worker.js':'86b0e195983303ea12f8541980536c889bfdf4abe85b414fee28ecacb5246158',
  'viewer.js':'c5c6d0351d861c86d30afe5e357787b4ec18ee7f1998de10535e3d0ba3b8ce62',
  'browser.js':'96608605d086e8e7d9eb3d6ce2942181d5e902c1c7e49fe781aa45bc3902a045',
}))assert.equal(sha(await readFile(resolve(fixed,name))),digest,name);
const inputs={};
for(const name of ['synthetic','link','invalid-url','duplicate','invalid','broken','cross-sheet','picture','batched','ambiguous-type','internal','mixed-rel','alias'])
  inputs[name]=await readFile(new URL(name+'.xlsx',import.meta.url));
for(const name of ['notes','notes-empty','notes-swapped','relative','comments-only',...controls])
  inputs[name]=await readFile(new URL('notes/'+name+'.xlsx',import.meta.url));
inputs.basic=await readFile(resolve(root,'samples/basic.xlsx'));
const font=await readFile('compat/font/fixtures/stix.ttf');
let candidate=await readFile(resolve(root,'native_converter_worker.js'),'utf8');
function hook(pattern,body){
  assert.equal([...candidate.matchAll(pattern)].length,1,String(pattern));
  candidate=candidate.replace(pattern,'$&'+body);
}
hook(/function \w+OoxmlPackage4read\(self, name\) \{/g,"mark('read',name);");
hook(/function \w+xlsx__read__sheet__cells__with__runs\(self, part, shared_runs\) \{/g,"mark('cells',part);");
hook(/function \w+xlsx__draw__plain__sheet_2einner\(workbook, sheet_ref,[^\n]+\) \{/g,"mark('draw',sheet_ref.part);");
hook(/const strings = \w+load__shared__strings\(self\);(?=\s+const rows = new \w+XlsxRowE)/g,"globalThis.sheetXml=new WeakRef(bytes);");
hook(/const _rich_cells = [\w$]+\._1;(?=\s+let rows = \w+sorted__rows\(_parsed\))/g,"globalThis.sheetCells=new WeakRef(_parsed);");
hook(/function \w+xlsx__plain__notes\(self, part\) \{[\s\S]*?data = _ok\._0;/g,"globalThis.noteXml=new WeakRef(data);");
hook(/function \w+xlsx11XlsxSession\(param0, param1, param2, param3, param4\) \{/g,'self.lastSession=new WeakRef(this);');
const sessionEnd=/return new \w+ResultGRP46f4ah6o3bdf7convert4xlsx11XlsxSession\w+Ok\(new \w+xlsx11XlsxSession\(selected, paint,/g;
assert.equal([...candidate.matchAll(sessionEnd)].length,1);
candidate=candidate.replace(sessionEnd,'self.retained=[new WeakRef(data),new WeakRef(writer)];$&');
candidate=`let counter;
function mark(kind,part){if(counter)postMessage({trace:{kind,part,at:Atomics.add(counter,0,1)}})}
addEventListener('message',event=>{
 if(event.data.counter){event.stopImmediatePropagation();counter=event.data.counter}
 if(event.data.inspect){event.stopImmediatePropagation();gc();
 const refs=event.data.inspect==='page'?[self.sheetXml,self.sheetCells]:event.data.inspect==='note'?[self.noteXml]:[self.lastSession,...(self.retained??[])];
 postMessage({live:refs.map(ref=>ref?!!ref.deref():null)})}
},true);\n`+candidate;
const mime={'.html':'text/html','.js':'text/javascript','.css':'text/css','.wasm':'application/wasm'};
const server=createServer(async(req,res)=>{
  try{
    const [mode,...pieces]=new URL(req.url,'http://localhost').pathname.slice(1).split('/');
    const name=pieces.join('/')+(!pieces.at(-1)?'index.html':'');
    const base=resolve(mode==='old-new'?old:mode==='252-new'?fixed:root), file=resolve(base,name);
    assert.ok(file.startsWith(base+sep));
    let body;
    if(name==='notes-ref.js'||(mode==='new-252'&&name==='native_converter_worker.js'))body=await readFile(resolve(fixed,'native_converter_worker.js'));
    else if(name==='ref.js'||(mode==='new-old'&&name==='native_converter_worker.js'))body=await readFile(resolve(old,'native_converter_worker.js'));
    else if(name==='native_converter_worker.js')body=candidate;
    else if(name==='viewer.js'){
      const original=await readFile(file,'utf8');
      assert.ok(original.includes('options.onPreviewComplete = resolve;'));
      body=original.replace('options.onPreviewComplete = resolve;','options.onPreviewComplete = v=>{window.callbacks++;resolve(v)};');
      if(mode==='new-new')body=body.replace('const viewer = bdf_create_viewer','const viewer = window.testViewer = bdf_create_viewer');
    }else body=await readFile(file);
    res.writeHead(200,{'Content-Type':mime[extname(file)]??'application/octet-stream','Cross-Origin-Opener-Policy':'same-origin','Cross-Origin-Embedder-Policy':'require-corp'}).end(body);
  }catch{res.writeHead(404).end();}
});
await new Promise((ok,fail)=>server.once('error',fail).listen(0,'127.0.0.1',ok));
const base='http://127.0.0.1:'+server.address().port;
let browser;
try{
  browser=await chromium.launch({args:['--js-flags=--expose-gc']});
  for(const mode of ['new-new','old-new','new-old','252-new','new-252']){
    const page=await browser.newPage();
    await page.addInitScript(mode=>{
      window.callbacks=0;window.done=0;window.events=[];window.requests=[];
      const counter=new Int32Array(new SharedArrayBuffer(4));
      window.sampleVisibleSheet=()=>{
        const canvas=document.querySelector('#preview canvas[data-loaded="ready"]');
        if(!canvas?.checkVisibility({visibilityProperty:true,opacityProperty:true}))return null;
        const box=canvas.getBoundingClientRect();
        if(!document.elementsFromPoint(box.left+.5,box.top+.5).includes(canvas))return null;
        const pixel=[...canvas.getContext('2d').getImageData(0,0,1,1).data];
        return pixel.join(',')==='206,49,9,255'?Atomics.add(counter,0,1):null;
      };
      const WorkerBase=Worker;
      window.Worker=class extends WorkerBase{
        constructor(...args){super(...args);this.monitored=String(args[0]).includes('native_converter_worker.js');
          if(!this.monitored)return;
          if(!['new-old','new-252'].includes(mode))this.postMessage({counter});
          this.addEventListener('message',({data})=>{if(data.trace)events.push(data.trace);
            if(data.id===this.firstPageId&&data.result?.bdf)events.push({kind:'first-page-response',at:Atomics.add(counter,0,1)});
            if(data.result?.previewKind==='sheetViews')events.push({kind:'outline',at:Atomics.add(counter,0,1)});
          });
        }
        postMessage(req,...rest){if(this.monitored&&req.type)requests.push([req.type,req.options?.acceptedPreviewKinds??null]);if(this.monitored && req.type==='page' && req.index===0 && window.hideRule){
            window.hiddenStream=req.stream;
            const sheet=new CSSStyleSheet();sheet.replaceSync(window.hideRule);
            document.adoptedStyleSheets=[...document.adoptedStyleSheets,sheet];
            window.revealSheet=()=>{sheet.replaceSync('');return window.sampleVisibleSheet()};
            window.hideRule=null;
          }
          if(this.monitored && req.type==='close' && req.stream===window.hiddenStream)window.hiddenClosed=true;
          if(this.monitored&&req.type==='page'&&req.index===0)this.firstPageId=req.id;
          super.postMessage(req,...rest);
          if(this.monitored&&req.type==='page'&&req.index===1&&window.replaceWith){
            const data=window.replaceWith;window.replaceWith=null;
            queueMicrotask(()=>{const input=document.querySelector('#file'),dt=new DataTransfer();
              dt.items.add(new File([Uint8Array.from(data)],'replacement.xlsx'));
              input.files=dt.files;input.dispatchEvent(new Event('change',{bubbles:true}));});
          }
        }
      };
      const draw=CanvasRenderingContext2D.prototype.drawImage;
      CanvasRenderingContext2D.prototype.drawImage=function(...args){
        const ret=draw.apply(this,args);
        if(this.canvas.closest('#preview')&&this.canvas.width&&this.canvas.height){
          const pixel=this.getImageData(0,0,1,1).data;
          const box=this.canvas.getBoundingClientRect(),visible=document.elementFromPoint(box.x+0.5,box.y+0.5)?.closest('#preview');
          if(visible && pixel[0]===206&&pixel[1]===49&&pixel[2]===9)events.push({kind:'red',at:Atomics.add(counter,0,1),pointer:getComputedStyle(this.canvas).pointerEvents});
        }
        return ret;
      };
      const dispatch=EventTarget.prototype.dispatchEvent;
      EventTarget.prototype.dispatchEvent=function(e){if(e.type==='conversiondone')window.done++;return dispatch.call(this,e);};
    },mode);
    const external=[];
    page.context().on('request',req=>{if(new URL(req.url()).protocol.startsWith('http')&&new URL(req.url()).origin!==base)external.push(req.url());});
    await page.goto(base+'/'+mode+'/viewer/?file=upstream-demo.bdf');
    await page.waitForFunction(()=>document.querySelector('#download')?.download==='upstream-demo.bdf');
    async function upload(name,bytes){
      await page.locator('#file').setInputFiles({name,mimeType:'application/octet-stream',buffer:bytes});
      const prompt=page.getByRole('button',{name:'フォントなしで続ける'});
      await Promise.race([prompt.waitFor({state:'visible'}),page.waitForFunction(()=>!document.querySelector('#file').disabled)]);
      if(await prompt.isVisible())await prompt.click();
      await page.waitForFunction(name=>!document.querySelector('#file').disabled &&
        (document.querySelector('#download').download===name.replace(/\.[^.]+$/,'.bdf') ||
         document.querySelector('#status').classList.contains('error')), name);
      const status=await page.locator('#status').innerText();
      assert.ok(!(await page.locator('#status').getAttribute('class'))?.includes('error'),status);
    }
    async function download(selector){
      const [saved]=await Promise.all([page.waitForEvent('download'),page.locator(selector).evaluate(el=>el.click())]);
      return [saved.suggestedFilename(), await readFile(await saved.path())];
    }
    await page.locator('#preview').scrollIntoViewIfNeeded();
    await upload('book.pdf',inputs.link);
    const [name,bytes]=await download('#download');assert.equal(name,'book.bdf');
    const report=await page.evaluate(()=>({events,requests,done,callbacks}));assert.equal(report.done,1);assert.equal(report.callbacks,1);
    const expected=await page.evaluate(async ({base,mode,data})=>{
      const {bdf_create_native_converter}=await import(base+'/'+mode+'/browser.js');
      const ref=bdf_create_native_converter(base+'/'+mode+'/ref.js');
      try{return [...(await ref.convert(Uint8Array.from(data),{name:'book.pdf'})).bdf]}finally{ref.terminate()}
    },{base,mode,data:[...inputs.link]});
    assert.deepEqual(bytes,Buffer.from(expected));assert.deepEqual(external,[]);
    if(mode==='new-new'){
      const red=report.events.find(e=>e.kind==='red'),outline=report.events.find(e=>e.kind==='outline');
      const later=report.events.filter(e=>e.part==='xl/worksheets/sheet3.xml');
      assert.ok(red && outline && later.some(e=>e.kind==='draw') && later.some(e=>e.kind==='cells') && later.some(e=>e.kind==='read'),JSON.stringify(report));
      assert.ok(later.every(e=>e.at>red.at));assert.ok(report.events.filter(e=>e.part==='xl/worksheets/sheet1.xml').every(e=>e.at>outline.at));
      assert.ok(report.requests.some(([type,kinds])=>type==='open'&&kinds?.includes('sheetViews')));
      console.log('PASS canvas',red.at,'before second sheet read/cells/draw',later.map(e=>e.at));
    }else if(['old-new','new-old'].includes(mode))assert.ok(!report.requests.some(([type])=>['page','finish','close'].includes(type)),JSON.stringify(report.requests));
    console.log('PASS',mode,name,sha(bytes),'completion',report.done,report.callbacks);
    let openHidden;
    if(mode==='new-new'){
      const result=await page.evaluate(async ({base,mode,inputs,font})=>{
        const {bdf_create_native_converter}=await import(base+'/'+mode+'/browser.js');
        const now=bdf_create_native_converter(base+'/'+mode+'/native_converter_worker.js'),ref=bdf_create_native_converter(base+'/'+mode+'/ref.js');
        const bytes=key=>Uint8Array.from(inputs[key]);
        const opt={name:'book.xlsx',progressivePreview:true,acceptedPreviewKinds:['sheetViews']};
        const check=(value,msg)=>{if(!value)throw Error(msg);};
        const same=(a,b)=>a.summary===b.summary&&a.format===b.format&&JSON.stringify(a.warnings)===JSON.stringify(b.warnings)&&a.bdf.length===b.bdf.length&&a.bdf.every((v,i)=>v===b.bdf[i]);
        const live=(inspect='session')=>new Promise(ok=>{const w=now.worker;function on({data}){if('live'in data){w.removeEventListener('message',on);ok(data.live)}}w.addEventListener('message',on);w.postMessage({inspect});});
        try{
          for(const [key,o] of [
            ['synthetic',{}],['synthetic',{progressivePreview:true}],['synthetic',{...opt,acceptedPreviewKinds:'sheetViews'}],
            ['synthetic',{...opt,params:{views:'print'}}],['synthetic',{...opt,params:{views:'both'}}],['synthetic',{...opt,pages:'2'}],
            ...['duplicate','invalid','picture','cross-sheet','ambiguous-type','internal','mixed-rel','alias'].map(key=>[key,opt])]){
            const a=await now.open(bytes(key),o),b=await ref.open(bytes(key),o);
            check(a.pages===0&&!('stream'in a)&&same(a,b),'fallback '+key+JSON.stringify(o));
          }
          for(const client of [ref,now]){
            const [result]=await Promise.allSettled([client.open(bytes('invalid-url'),opt)]);
            check(result.status==='rejected'&&result.reason.message==='xlsx: unsupported hyperlink URL',
              'invalid hyperlink must reject open, before returning a stream: '+JSON.stringify(result));
          }
          const samples=[];
          for(const key of ['synthetic','link','batched','notes']){
            for(const fontFiles of [[],[{name:'stix.ttf',bytes:Uint8Array.from(font)}]]){
              const options={...opt,fontFiles,params:{hidden:true}};
              const batch=await ref.convert(bytes(key),options);
              for(const order of [[],[0],[2,0,2]]){
                const opened=await now.open(bytes(key),options);
                check(opened.previewKind==='sheetViews'&&(await live()).every(Boolean),'session');
                const pages=await Promise.all(order.map(i=>now.page(opened.stream,i)));
                if(order.length)check((await live('page')).every(v=>v===false),'temporary sheet XML/cells retained');
                if(key==='notes'&&order.length)check((await live('note'))[0]===false,'temporary comment XML retained');
                if(order.length===3)check(pages[0].bdf.every((v,i)=>v===pages[2].bdf[i]),'duplicate');
                if(key==='synthetic'&&order.length===1)samples.push([[...pages[0].bdf],[...batch.bdf],!!fontFiles.length]);
                check(same(await now.finish(opened.stream),batch),'finish '+key+order);
                check((await live()).every(v=>!v),'finish retained');
              }
            }
          }
          const a=await now.open(bytes('synthetic'),opt),b=await now.open(bytes('link'),opt);
          await Promise.all([now.page(a.stream,1),now.page(b.stream,0)]);await now.close(a.stream);await now.close(a.stream);
          check(same(await now.finish(b.stream),await ref.convert(bytes('link'),opt)),'switch');
          const closing=await now.open(bytes('notes'),opt);await now.page(closing.stream,0);await now.close(closing.stream);check((await live()).every(v=>!v),'close retained');
          const bad=await now.open(bytes('broken'),opt);await now.page(bad.stream,0);
          let failed=false;try{await now.page(bad.stream,1)}catch{failed=true}check(failed,'broken');check((await live()).every(v=>!v),'failure retained');
          return samples;
        }finally{now.terminate();ref.terminate();}
      },{base,mode,inputs:Object.fromEntries(Object.entries(inputs).map(([k,v])=>[k,[...v]])),font:[...font]});
      console.log('PASS malformed hyperlink rejected by candidate and reference open: xlsx: unsupported hyperlink URL');
      for(const [one,all,hasFont] of result){
        const part=await BdfDocument.open(new BufferSource(Uint8Array.from(one))),whole=await BdfDocument.open(new BufferSource(Uint8Array.from(all)));
        const view=part.manifest.views[0]; assert.deepEqual(view,whole.manifest.views[0]);assert.ok(view.textIndex&&Object.keys(view.tiles).length);
        assert.ok(part.manifest.parts.some(p=>p.t==='font')===hasFont);
        assert.deepEqual(part.manifest.tables,whole.manifest.tables.filter(t=>t.view===view.id));
        assert.ok(part.manifest.tables.length);for(const t of part.manifest.tables)assert.equal(Buffer.from(await part.part(t.part)).subarray(0,4).toString(),'PAR1');
        for(const p of part.manifest.parts)assert.deepEqual(await part.part(p.h),await whole.part(p.h));
      }
      console.log('PASS standalone sheet resources, legacy, finish, order, close, failure, GC');
      await page.selectOption('#view','sheet3');
      await page.waitForFunction(()=>{const canvas=document.querySelector('#preview canvas[data-loaded="ready"]');
        return canvas && [...canvas.getContext('2d').getImageData(0,0,1,1).data].join(',')==='21,128,40,255';});
      await page.fill('#search','Alpha');await page.click('#search-form button[type="submit"]');
      await page.waitForFunction(()=>document.querySelector('#search-status').textContent.includes('/'));
      const copied=await page.evaluate(async url=>{
        const mod=await import(url);const host=document.querySelector('#preview'),select=document.getSelection();
        const cells=[...host.querySelectorAll('[aria-colindex] span[data-bdf-ordinal]')];
        const first=cells.find(n=>n.textContent.includes('Alpha')),last=cells.find(n=>n.textContent==='1');
        if(!first||!last)return null;
        const range=document.createRange();range.setStart(first.firstChild,0);range.setEnd(last.firstChild,last.firstChild.length);
        select.removeAllRanges();select.addRange(range);
        return mod.bdf_selection_cells_async(host);
      },base+'/'+mode+'/browser.js');
      assert.ok(JSON.stringify(copied).includes('Alpha'),JSON.stringify(copied));
      openHidden=async rule=>{
        await page.locator('#preview').scrollIntoViewIfNeeded();
        await page.evaluate(rule=>{events.length=0;window.hideRule=rule;window.hiddenClosed=false},rule);
        await page.locator('#file').setInputFiles({name:'hidden.xlsx',mimeType:'application/octet-stream',buffer:inputs.link});
        await page.waitForFunction(()=>{
          const c=document.querySelector('#preview canvas[data-loaded="ready"]');
          return !window.hideRule && c && window.sampleVisibleSheet()===null
            && c.getContext('2d').getImageData(0,0,1,1).data[0]===206;
        });
        // Give an incorrectly advancing worker a chance to report its actual XML/cell/draw entries.
        await page.waitForTimeout(350);
        assert.deepEqual(await page.evaluate(()=>events.filter(e=>e.part==='xl/worksheets/sheet3.xml')),[]);
      }
      const scrollClip='.demo:has(> #preview){position:fixed;top:40px;left:100px;width:640px;height:12px;overflow:auto}';
      for(const rule of ['#preview {visibility:hidden}',':has(> #preview) {opacity:0}',':has(> #preview) {clip-path:inset(50%)}',scrollClip]){
        await openHidden(rule);
        const visible=await page.evaluate(scroll=>{
          if(!scroll)return window.revealSheet();
          const canvas=document.querySelector('#preview canvas'),clip=document.querySelector('#preview').parentElement;
          clip.scrollTop+=canvas.getBoundingClientRect().top-clip.getBoundingClientRect().top-2;
          return window.sampleVisibleSheet();
        },rule===scrollClip);
        assert.notEqual(visible,null);
        await page.waitForFunction(()=>!document.querySelector('#file').disabled&&document.querySelector('#download').download==='hidden.bdf');
        const later=await page.evaluate(()=>events.filter(e=>e.part==='xl/worksheets/sheet3.xml'));
        for(const kind of ['read','cells','draw'])assert.ok(later.some(e=>e.kind===kind));
        assert.ok(later.every(e=>e.at>visible));
        console.log('PASS',rule,'second entries while hidden: 0; visible pixel',visible,'then',later.map(e=>e.at));
        if(rule===scrollClip)await page.evaluate(()=>window.revealSheet());
      }
      const beforeCancel=await page.evaluate(()=>done);
      await openHidden('#preview {visibility:hidden}');
      await page.locator('#file').setInputFiles({name:'fallback.xlsx',mimeType:'application/octet-stream',buffer:inputs['cross-sheet']});
      await page.waitForFunction(()=>window.hiddenClosed && document.querySelector('#download').download==='fallback.bdf');
      await page.evaluate(()=>window.revealSheet());
      assert.equal(await page.evaluate(()=>done),beforeCancel+1);
      console.log('PASS hidden generation closed; replacement alone completed');
      const previous=await page.evaluate(()=>done);
      await page.evaluate(data=>{window.replaceWith=data},[...inputs.synthetic]);
      await page.locator('#file').setInputFiles({name:'abandoned.xlsx',mimeType:'application/octet-stream',buffer:inputs.link});
      await page.waitForFunction(()=>!document.querySelector('#file').disabled&&document.querySelector('#download').download==='replacement.bdf');
      assert.equal(await page.evaluate(()=>done),previous+1);assert.equal(await page.evaluate(()=>callbacks),previous+1);
      await page.locator('#file').setInputFiles({name:'broken.xlsx',mimeType:'application/octet-stream',buffer:inputs.broken});
      await page.waitForFunction(()=>!document.querySelector('#file').disabled&&document.querySelector('#status').classList.contains('error'));
      assert.ok(await page.locator('#download').isHidden());assert.equal(await page.evaluate(()=>done),previous+1);
      console.log('PASS switched while page(1) ran, stale completion suppressed, late failure disables download');
    }
    for(const key of (mode==='new-new'?['basic','notes']:['basic'])){
      await page.locator('#preview').scrollIntoViewIfNeeded();
      const start=await page.evaluate(()=>{events.length=0;requests.length=0;return [done,callbacks]});
      await upload(key+'.pdf',inputs[key]);
      const report=await page.evaluate(()=>({events,requests,done,callbacks}));
      assert.equal(report.done,start[0]+1);assert.equal(report.callbacks,start[1]+1);
      const progressive=mode==='new-new'||mode==='252-new';
      assert.equal(report.requests.some(([type])=>type==='page'),progressive);
      const [name,data]=await download('#download');
      assert.equal(name,key+'.bdf');
      const reference=await page.evaluate(async ({url,base,mode,input,key})=>{
        const api=await import(base+'/'+mode+'/browser.js');
        const worker=api.bdf_create_native_converter(url);
        try{return [...(await worker.convert(Uint8Array.from(input),{name:key+'.pdf'})).bdf]}finally{worker.terminate()}
      },{url:base+'/'+mode+'/notes-ref.js',base,mode,input:[...inputs[key]],key});
      assert.deepEqual(data,Buffer.from(reference));
      if(key==='notes'){
        const find=kind=>report.events.find(e=>e.kind===kind)?.at;
        const reads=part=>report.events.filter(e=>e.kind==='read'&&e.part===part).map(e=>e.at);
        const comment=reads('xl/comments/comment1.xml')[0],response=find('first-page-response');
        const red=report.events.find(e=>e.kind==='red'&&e.at>response)?.at;
        const later=report.events.filter(e=>e.part==='xl/worksheets/sheet3.xml');
        const second=reads('xl/comments/comment3.xml')[0];
        assert.ok(report.events.filter(e=>e.part==='xl/worksheets/sheet1.xml').every(e=>e.at>find('outline')));
        assert.ok(find('outline')<comment&&comment<response&&response<red&&red<second);
        for(const k of ['cells','read','draw'])assert.ok(later.some(e=>e.kind===k));
        assert.ok(later.every(e=>e.at>red));
        assert.ok(!report.events.some(e=>e.kind==='read'&&e.part.endsWith('.vml')));
        console.log('PASS first comment',comment,'page response',response,'visible pixel',red,'second entries',later,'second comment',second);
      }
      console.log('PASS',mode,key,progressive?'progressive':'batch','download',sha(data),'completion 1/1');
    }
    if(mode==='new-new')await verifyNotes(page,base,mode,inputs);
    {
      await upload('figure-250.bdf',await readFile(new URL('figure-250.bdf',import.meta.url)));
      await page.locator('[data-export-run="md"]').evaluate(el=>el.click());
      await page.waitForFunction(()=>document.querySelector('[data-export-md-save]')?.download || document.querySelector('[data-export-panel="md"] .error'));
      assert.match(await page.locator('[data-export-markdown]').inputValue(),/Note &amp;copy;/);
      const [zip,archive]=await download('[data-export-md-save]');
      assert.equal(zip,'figure-250.zip');assert.ok(archive.includes(Buffer.from('PNG')));
      if(mode==='new-new')globalThis.referenceMarkdown=archive;
      else assert.deepEqual(archive,globalThis.referenceMarkdown);
      console.log('PASS',mode,'image Markdown archive',sha(archive));
    }
    if(mode==='new-new'){
      await page.addStyleTag({content:'#preview canvas {pointer-events:none}'});
      await page.locator('#preview').scrollIntoViewIfNeeded();
      const initial=await page.evaluate(()=>{events.length=0;return {done,callbacks}});
      await upload('pointer.pdf',inputs.link);
      const report=await page.evaluate(()=>({events,done,callbacks,pointer:getComputedStyle(document.querySelector('#preview canvas')).pointerEvents}));
      const first=report.events.find(e=>e.kind==='red'&&e.pointer==='none');
      const second=report.events.filter(e=>e.part==='xl/worksheets/sheet3.xml');
      for(const kind of ['cells','read','draw'])assert.ok(second.some(e=>e.kind===kind));
      assert.ok(first&&second.every(e=>e.at>first.at),JSON.stringify(report));
      assert.equal(report.pointer,'none');
      assert.equal(report.done,initial.done+1);assert.equal(report.callbacks,initial.callbacks+1);
      const image=PNG.sync.read(await page.locator('#preview canvas[data-loaded="ready"]').screenshot());
      let ink=0;
      for(let i=0;i<image.data.length;i+=4){
        if(image.data[i]===206&&image.data[i+1]===49&&image.data[i+2]===9)ink++;
      }
      assert.ok(ink>0,'expected visible first-sheet ink in Chromium screenshot');
      const [pointerName,pointerBdf]=await download('#download');
      assert.equal(pointerName,'pointer.bdf');assert.deepEqual(pointerBdf,Buffer.from(expected));
      console.log('PASS pointer-events:none; red pixel',first.at,'then',second.map(e=>e.at),
        'completion 1/1; screenshot pixels',ink,'BDF',sha(pointerBdf));
      const before=await page.evaluate(()=>done);
      await openHidden(':has(> #preview) {clip-path:inset(50%)}');
      await page.evaluate(()=>window.testViewer.destroy());
      await page.waitForFunction(()=>window.hiddenClosed);
      await page.evaluate(()=>window.revealSheet());
      await page.waitForTimeout(350);
      assert.deepEqual(await page.evaluate(()=>events.filter(e=>e.part==='xl/worksheets/sheet3.xml')),[]);
      assert.equal(await page.evaluate(()=>done),before);
      console.log('PASS destroyed clipped generation closed without later sheet reads or completion');
    }
    assert.deepEqual(external,[],'external hyperlink requests');
    await page.close();
  }
}finally{await browser?.close();await new Promise(ok=>server.close(ok));}
