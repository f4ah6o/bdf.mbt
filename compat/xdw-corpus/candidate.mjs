// One bounded child process per document; no publisher content is checked in.
import fs from 'node:fs';
import { BdfDocument, BufferSource, walk, NoopSink, extractText } from '@bdfkit/core';
import { corpus_pages, corpus_convert, corpus_warnings } from '../../_build/js/debug/build/compat/xdw-corpus/generated/generated.js';
import {isBlankText,layoutText,pageRun} from './text-layout.mjs';
const file=process.argv[2];
try {
  if(!file||!fs.statSync(file).isFile()||fs.statSync(file).size>32*1024*1024)throw Error('input is not a regular file within 32 MiB');
  const input=fs.readFileSync(file);
  const pages=corpus_pages(input).replace(/\n$/,'').split('\n');
  const bytes=corpus_convert(input);
  if(bytes.length>128*1024*1024)throw Error('candidate BDF exceeds 128 MiB');
  const doc=await BdfDocument.open(new BufferSource(bytes));
  const view=doc.manifest.views.find(v=>v.kind==='fixed');
  if(!view||view.pages.length>2000)throw Error('missing fixed view or excessive pages');
  const index=await doc.textIndex(view);
  const render=[];const text=[];const indexText=[];const rawRender=[];const layoutRuns=[];
  for(let page=0;page<view.pages.length;page++){
    const p=view.pages[page]; const counts={}; const rawCounts={};const runs=[];let visited=0,instructions=0;
    for(const layer of p.layers){
      await doc.ensure(layer.obj);
      const visit=(hash,depth=0)=>{
        if(depth>64||++visited>100000)throw Error('object traversal limit');
        const object=doc.objectSync(hash); const sink=new NoopSink();
        const count=(kind,args)=>{rawCounts[kind]=(rawCounts[kind]??0)+1;if(kind!=='text'||!isBlankText(args[0]))counts[kind]=(counts[kind]??0)+1;};
        for(const name of ['fillRect','fillPath','fillPathAt'])sink[name]=(...args)=>count('fill',args);
        sink.fillPathRun=(rule,glyphs)=>{for(const g of glyphs)count('fill',[rule,g]);};
        for(const name of ['strokeRect','strokePath'])sink[name]=(...args)=>count('stroke',args);
        for(const name of ['fillText','strokeText'])sink[name]=(...args)=>count('text',args);
        for(const name of ['image','imageSub'])sink[name]=(...args)=>count('image',args);
        sink.use=i=>visit(object.objects[i],depth+1);sink.useAt=i=>visit(object.objects[i],depth+1);
        walk(object,sink,()=>{if(++instructions>1000000)throw Error('render instruction limit');});
      };visit(layer.obj);
      runs.push(...extractText(doc.objectSync(layer.obj),h=>doc.objectSync(h)).filter(r=>!r.altText).map(pageRun));
    }
    render.push({page:page+1,counts});
    let value='';
    for(const run of index.filter(r=>r.a===page))value+=(value?(run.sep===2?'\n':run.sep===1?' ':''):'')+run.text;
    indexText.push(value);text.push(layoutText(runs));layoutRuns.push(runs);rawRender.push({page:page+1,counts:rawCounts});
  }
  process.stdout.write(JSON.stringify({pages,render,text,indexText,rawRender,layoutRuns,warnings:JSON.parse(corpus_warnings()),bdfBytes:bytes.length}));
}catch(e){console.error(e.stack??e.message);process.exitCode=1;}
