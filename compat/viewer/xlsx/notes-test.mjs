import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {BufferSource,BdfDocument} from '@bdfkit/core';
import {PNG} from 'pngjs';

export const controls=['external','unknown','missing-vml','duplicate-id','duplicate-kind',
  'wrong-type','hidden-owner','alias-target','companion-rels','case-override','missing-owner','missing-comments','orphan-vml','blank-mode'];

export async function verifyNotes(page,base,mode,inputs){
  const results=await page.evaluate(async ({base,mode,inputs,controls})=>{
    const api=await import(base+'/'+mode+'/browser.js');
    const now=api.bdf_create_native_converter(base+'/'+mode+'/native_converter_worker.js');
    const ref=api.bdf_create_native_converter(base+'/'+mode+'/notes-ref.js');
    const renderer=api.bdf_create_render_worker(base+'/'+mode+'/render_worker.js');
    const opt={name:'book.xlsx',progressivePreview:true,acceptedPreviewKinds:['sheetViews']};
    const check=(value,message)=>{if(!value)throw Error(message)};
    const bytes=key=>Uint8Array.from(inputs[key]);
    const same=(a,b)=>a.format===b.format&&a.summary===b.summary&&JSON.stringify(a.warnings)===JSON.stringify(b.warnings)
      &&a.bdf.length===b.bdf.length&&a.bdf.every((v,i)=>v===b.bdf[i]);
    async function image(buffer,view){
      await renderer.open({kind:'buffer',buffer:buffer.slice().buffer});
      const bitmap=await renderer.sheet(view,{x:0,y:0,w:320,h:100},1);
      const canvas=document.createElement('canvas');
      canvas.width=bitmap.width;canvas.height=bitmap.height;
      canvas.getContext('2d').drawImage(bitmap,0,0);bitmap.close();
      return canvas.toDataURL().split(',')[1];
    }
    const results=[];
    try{
      for(const key of controls){
        const reference=await Promise.allSettled([ref.open(bytes(key),opt)]);
        const candidate=await Promise.allSettled([now.open(bytes(key),opt)]);
        const a=candidate[0],b=reference[0];
        check(a.status===b.status,'fallback phase '+key);
        if(a.status==='rejected')check(a.reason.message===b.reason.message,'fallback error '+key);
        else check(a.value.pages===0&&!('stream'in a.value)&&same(a.value,b.value),'fallback '+key);
      }
      for(const key of ['basic','notes','notes-swapped','notes-empty','relative','comments-only']){
        const input=bytes(key),batch=await ref.convert(input,opt);
        const legacy=await now.open(input,{name:opt.name});
        check(legacy.pages===0&&!('stream'in legacy)&&same(legacy,batch),'legacy '+key);
        const direct=await now.open(input,opt);
        check(direct.previewKind==='sheetViews'&&same(await now.finish(direct.stream),batch),'immediate finish '+key);
        const opened=await now.open(input,opt),parts=[];
        for(const i of [1,0,1])parts.push((await now.page(opened.stream,i)).bdf);
        check(parts[0].length===parts[2].length&&parts[0].every((v,i)=>v===parts[2][i]),'repeat '+key);
        const final=await now.finish(opened.stream);
        check(same(final,batch),'final '+key);
        for(const [index,view] of [[1,'sheet1'],[0,'sheet3']]){
          const preview=await image(parts[index],view),finished=await image(final.bdf,view);
          const reference=await image(batch.bdf,view);
          check(preview===reference&&finished===reference,'render '+key+' '+view);
          results.push({key,view,preview,part:[...parts[index]],whole:[...batch.bdf]});
        }
      }
      for(const params of [{views:'print'},{views:'both'}]){
        const opts={...opt,params},a=await now.open(bytes('notes'),opts),b=await ref.open(bytes('notes'),opts);
        check(a.pages===0&&!('stream'in a)&&same(a,b),'print fallback '+params.views);
      }
    }finally{now.terminate();ref.terminate();renderer.terminate();}
    return results;
  },{base,mode,controls,inputs:Object.fromEntries(Object.entries(inputs).map(([k,v])=>[k,[...v]]))});
  for(const {key,view,preview,part,whole} of results){
    const [single,batch]=await Promise.all([part,whole].map(b=>BdfDocument.open(new BufferSource(Uint8Array.from(b)))));
    assert.deepEqual(single.manifest.views,[batch.manifest.views.find(v=>v.id===view)]);
    assert.deepEqual(single.manifest.tables??[],(batch.manifest.tables??[]).filter(t=>t.view===view));
    for(const p of single.manifest.parts)assert.deepEqual(await single.part(p.h),await batch.part(p.h));
    if(key==='basic')continue;
    const label=({'notes-swapped':'notesSwapped','notes-empty':'notesEmpty'})[key]??'notes';
    const png=PNG.sync.read(await readFile(new URL('notes/'+label+'-'+view+'.png',import.meta.url)));
    assert.deepEqual(PNG.sync.read(Buffer.from(preview,'base64')).data,png.data,key+' '+view);
  }
  console.log('PASS note ownership controls, fixed #252 default/finish bytes and ordered warnings, standalone resources and A1/B1/empty pixels');
}
