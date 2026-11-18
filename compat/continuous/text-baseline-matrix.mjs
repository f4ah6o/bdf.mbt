import assert from 'node:assert/strict';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {readFile,mkdir,writeFile} from 'node:fs/promises';
import {createServer} from 'node:http';
import {createHash} from 'node:crypto';
import {execFileSync} from 'node:child_process';
import {chromium} from 'playwright';
import {encodeDiagramDocument} from '../../plugin/src/diagram-bdf.js';
const root=path.resolve(path.dirname(fileURLToPath(import.meta.url)),'../..');
const out=path.resolve(process.argv[2]??'_scratch/text-baseline/matrix');
await mkdir(out); // Exclusive destination: never overwrite evidence.
const sha=b=>createHash('sha256').update(b).digest('hex');
const files={'/browser.js':'_build/js/debug/build/browser/browser.js','/worker.js':'_build/js/debug/build/render_worker/render_worker.js','/jp.ttf':'site/form/fonts/MPLUS1p-Regular.ttf','/latin.ttf':'compat/font/fixtures/stix.ttf'};
const bytes=Object.fromEntries(await Promise.all(Object.entries(files).map(async([k,v])=>[k,await readFile(path.join(root,v))])));
const coverage={};
for(const [url,chars] of [['/jp.ttf','Hello日本語'],['/latin.ttf','Hello']]){
 const charset=execFileSync('fc-query',['--format','%{charset}',path.join(root,files[url])],{encoding:'utf8'}).trim();
 const ranges=charset.split(/\s+/).map(s=>s.split('-').map(x=>parseInt(x,16)));
 const has=c=>ranges.some(([lo,hi=lo])=>c.codePointAt(0)>=lo&&c.codePointAt(0)<=hi);
 assert.ok([...chars].every(has),`font cmap coverage missing: ${url}`);
 coverage[url]={charset,required:chars,covered:[...chars].map(c=>[c,has(c)]),japanese:[...'日本語'].map(c=>[c,has(c)])};
}
assert.ok(coverage['/latin.ttf'].japanese.every(([,v])=>!v),'fallback control needs absent Japanese glyphs');
const documents={};const rows=[];
for(const text of ['Hello','日本語','Hello日本語']) for(const baseline of ['top','alphabetic']) rows.push({text,baseline,y:45+rows.length*68});
for(const mode of ['common','fallback']){
 const family=mode==='common'?'AuditJP':'AuditLatin, AuditJP';
 documents[`/${mode}.bdf`]=Buffer.from(await encodeDiagramDocument({source:'baseline-matrix',title:'Synthetic baseline matrix',pages:[0,1].map(()=>({width:500,height:470,primitives:rows.map(r=>({kind:'text',x:30,y:r.y,text:r.text,fontSize:24,family,baseline:r.baseline,advance:210}))}))}));
 await writeFile(path.join(out,mode+'.bdf'),documents[`/${mode}.bdf`],{flag:'wx'});
}
const server=createServer((req,res)=>{const u=new URL(req.url,'http://localhost').pathname;if(u==='/'){res.setHeader('Content-Type','text/html');res.end('<!doctype html><meta charset="utf-8"><style>body{margin:0}#host{position:relative;width:760px;height:640px;overflow:auto}</style><div id="host"></div>');return;}const b=bytes[u]??documents[u];if(!b){res.writeHead(404).end();return;}res.setHeader('Content-Type',u.endsWith('.js')?'text/javascript':u.endsWith('.ttf')?'font/ttf':'application/octet-stream');res.end(b)});
await new Promise(r=>server.listen(0,'127.0.0.1',r));
const browser=await chromium.launch({headless:true});const results=[];
try{
 for(const dpr of [1,2]) for(const zoom of [.75,1,1.5]) for(const mode of ['common','fallback']){
  const page=await browser.newPage({viewport:{width:1000,height:850},deviceScaleFactor:dpr});const errors=[];page.on('pageerror',e=>errors.push(String(e)));
  await page.goto(`http://127.0.0.1:${server.address().port}`);
  await page.evaluate(()=>{window.drawCalls=[];const orig=CanvasRenderingContext2D.prototype.fillText;CanvasRenderingContext2D.prototype.fillText=function(text,x,y,...rest){drawCalls.push({text,font:this.font,baseline:this.textBaseline,x,y,matrix:[...['a','b','c','d','e','f'].map(k=>this.getTransform()[k])]});return orig.call(this,text,x,y,...rest)}});
  await page.evaluate(async({mode,zoom})=>{
   for(const [family,url] of [['AuditJP','/jp.ttf'],['AuditLatin','/latin.ttf']]){const f=await new FontFace(family,`url(${url})`).load();document.fonts.add(f)}await document.fonts.ready;
   window.api=await import('/browser.js');const host=document.querySelector('#host');
   await api.mount_bdf_interactive_async(host,new Uint8Array(await(await fetch(`/${mode}.bdf`)).arrayBuffer()),'continuous');api.bdf_set_zoom(host,zoom);
  },{mode,zoom});
  await page.waitForFunction(()=>document.querySelectorAll('[data-bdf-ordinal]').length>=6);
  const run={mode,dpr,zoom,errors,pages:[]};const cdp=await page.context().newCDPSession(page);await cdp.send('DOM.enable');await cdp.send('CSS.enable');
  for(let p=0;p<2;p++){
   await page.evaluate(p=>api.bdf_scroll_to_page(document.querySelector('#host'),p),p);
   await page.waitForFunction(p=>document.querySelector(`canvas[data-bdf-page-index="${p}"]`),p);
   await page.waitForTimeout(200);
   const measured=await page.evaluate(({p,rows})=>{
    const host=document.querySelector('#host');const finds=Object.fromEntries([...new Set(rows.map(r=>r.text))].map(t=>[t,api.bdf_find(host,t,0)]));const canvas=host.querySelector(`canvas[data-bdf-page-index="${p}"]`),b=canvas.getBoundingClientRect(),hb=host.getBoundingClientRect();const origin={x:b.x-hb.x+host.scrollLeft,y:b.y-hb.y+host.scrollTop};
    const image=canvas.getContext('2d').getImageData(0,0,canvas.width,canvas.height),sx=canvas.width/b.width,sy=canvas.height/b.height;
    const spans=[...host.querySelector(`[data-bdf-layer][data-bdf-page-index="${p}"]`).querySelectorAll('[data-bdf-ordinal]')];
    const measurements=rows.map((row,i)=>{
     const span=spans[i];if(!span)throw Error(`missing span ${p}/${i}`);span.id=`audit-${p}-${i}`;const r=span.getBoundingClientRect(),range=document.createRange();range.selectNodeContents(span);const rr=range.getBoundingClientRect();
     const cssScale=b.width/500;const start=i===0?0:Math.floor((rows[i-1].y+row.y)/2*cssScale*sy),end=i===rows.length-1?image.height:Math.floor((row.y+rows[i+1].y)/2*cssScale*sy);
     let x0=Infinity,y0=Infinity,x1=-1,y1=-1;
     for(let y=start;y<end;y++)for(let x=0;x<image.width;x++){const k=(y*image.width+x)*4;if(image.data[k+3]>100&&image.data[k]<100&&image.data[k+1]<100&&image.data[k+2]<100){x0=Math.min(x0,x);x1=Math.max(x1,x);y0=Math.min(y0,y);y1=Math.max(y1,y)}}
     if(!Number.isFinite(x0)||x1<0||y0<=start||y1>=end-1)throw Error(`ink absent or touches partition: ${p}/${i}`);
     const box=z=>({x:z.x-b.x,y:z.y-b.y,w:z.width,h:z.height});
     const ink={x:x0/sx,y:y0/sy,w:(x1-x0+1)/sx,h:(y1-y0+1)/sy};
     const search=finds[row.text].rects.filter(v=>v.page===p).map(v=>({...v,x:v.x-origin.x,y:v.y-origin.y}));
     return{...row,id:span.id,ordinal:span.dataset.bdfOrdinal,span:box(r),range:box(rr),ink,search,scale:cssScale,text:span.textContent};
    });
    return{page:p,spanCount:spans.length,canvas:{width:canvas.width,height:canvas.height,css:boxCanvas(b),sx,sy},measurements};
    function boxCanvas(r){return{x:r.x,y:r.y,w:r.width,h:r.height}}
   },{p,rows});
   for(const m of measured.measurements){
    const doc=await cdp.send('DOM.getDocument');const {nodeId}=await cdp.send('DOM.querySelector',{nodeId:doc.root.nodeId,selector:'#'+m.id});m.fonts=(await cdp.send('CSS.getPlatformFontsForNode',{nodeId})).fonts;
    await page.locator('#'+m.id).scrollIntoViewIfNeeded();
    const b=await page.locator('#'+m.id).boundingBox();const y=b.y+m.ink.y+m.ink.h/2-m.span.y;
    await page.evaluate(()=>getSelection().removeAllRanges());await page.mouse.move(b.x+.1,y);await page.mouse.down();await page.mouse.move(b.x+b.width-.1,y,{steps:12});await page.mouse.up();
    m.interaction=await page.evaluate(({id,x,y})=>{
     const span=document.getElementById(id),hit=document.elementFromPoint(x,y),caret=document.caretRangeFromPoint(x,y);const selection=getSelection().toString();
     const event=new ClipboardEvent('copy',{bubbles:true,cancelable:true,clipboardData:new DataTransfer()});span.dispatchEvent(event);
     return{selected:selection,copy:event.clipboardData.getData('text/plain'),prevented:event.defaultPrevented,hit:hit?.closest('[data-bdf-ordinal]')?.id,caret:caret?.startContainer?.parentElement?.closest('[data-bdf-ordinal]')?.id};
    },{id:m.id,x:b.x+m.ink.x+m.ink.w/2-m.span.x,y});
   }
   run.pages.push(measured);
  }
  run.multiline=await page.evaluate(()=>{const spans=[...document.querySelectorAll('[data-bdf-ordinal]')],a=spans[0],b=spans.at(-1);const r=document.createRange();r.setStart(a.firstChild,0);r.setEnd(b.firstChild,b.textContent.length);getSelection().removeAllRanges();getSelection().addRange(r);const ev=new ClipboardEvent('copy',{bubbles:true,cancelable:true,clipboardData:new DataTransfer()});a.dispatchEvent(ev);return{spans:spans.map(e=>e.textContent),selected:getSelection().toString(),copy:ev.clipboardData.getData('text/plain'),prevented:ev.defaultPrevented}});
  run.drawCalls=await page.evaluate(()=>drawCalls);run.fontStatus=await page.evaluate(()=>[...document.fonts].map(f=>({family:f.family,status:f.status})));
  await page.screenshot({path:path.join(out,`${mode}-${zoom}-${dpr}.png`)});results.push(run);await page.close();
 }
 const metadata={source:execFileSync('git',['rev-parse','HEAD'],{cwd:root,encoding:'utf8'}).trim(),browser:browser.version(),playwright:JSON.parse(await readFile(path.join(root,'node_modules/playwright/package.json'))).version,platform:process.platform,coverage,hashes:Object.fromEntries(Object.entries({...bytes,...documents}).map(([k,v])=>[k,sha(v)])),lock:sha(await readFile(path.join(root,'package-lock.json'))),protocol:sha(await readFile(path.join(root,'compat/continuous/text-baseline-matrix.md')))};
 await writeFile(path.join(out,'measurements.json'),JSON.stringify({metadata,results},null,2),{flag:'wx'});console.log(JSON.stringify({out,conditions:results.length,lines:results.reduce((n,r)=>n+r.pages.reduce((n,p)=>n+p.measurements.length,0),0)}));
}finally{await browser.close();await new Promise(r=>server.close(r))}
