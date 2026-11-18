import assert from 'node:assert/strict';
import {readFile,writeFile} from 'node:fs/promises';
const data=JSON.parse(await readFile(process.argv[2],'utf8'));
assert.equal(data.results.length,12);
const conditionKey=r=>`${r.mode}/${r.zoom}/${r.dpr}`;
const expectedConditions=['common','fallback'].flatMap(mode=>[.75,1,1.5].flatMap(zoom=>[1,2].map(dpr=>conditionKey({mode,zoom,dpr})))).sort();
assert.deepEqual(data.results.map(conditionKey).sort(),expectedConditions,'exact Cartesian condition set required');
const summary={conditions:12,runs:0,findings:[],maxSearchDelta:0,maxInkOverflow:0,checks:{copy:0,drag:0,hit:0,caret:0,font:0,search:0,ink:0,multipage:0}};
const overflow=(a,b)=>({left:a.x-b.x,top:a.y-b.y,right:b.x+b.w-a.x-a.w,bottom:b.y+b.h-a.y-a.h});
for(const r of data.results){
 assert.deepEqual(r.errors,[]);assert.equal(r.pages.length,2);assert.deepEqual(r.pages.map(p=>p.page),[0,1]);
 assert.ok(r.fontStatus.length===2&&r.fontStatus.every(f=>f.status==='loaded'));
 assert.ok(r.drawCalls.length>=12&&r.drawCalls.every(c=>c.font.includes('Audit')));
 for(const baseline of ['top','alphabetic'])assert.ok(r.drawCalls.some(c=>c.baseline===baseline));
 for(const p of r.pages){assert.equal(p.measurements.length,6);assert.equal(p.spanCount,6);assert.deepEqual(p.measurements.map(m=>[m.text,m.baseline]),['Hello','日本語','Hello日本語'].flatMap(text=>['top','alphabetic'].map(baseline=>[text,baseline])));for(const m of p.measurements){
  summary.runs++;const id={mode:r.mode,dpr:r.dpr,zoom:r.zoom,page:p.page,text:m.text,baseline:m.baseline};
  const check=(kind,ok,detail)=>{if(ok)summary.checks[kind]++;else summary.findings.push({...id,kind,detail})};
  check('copy',m.interaction.prevented&&m.interaction.copy===m.text,m.interaction);
  check('drag',m.interaction.selected===m.text,m.interaction.selected);
  check('hit',m.interaction.hit===m.id,m.interaction.hit);check('caret',m.interaction.caret===m.id,m.interaction.caret);
  const expected=r.mode==='common'?['MPLUS1p-Regular']:m.text==='Hello'?['STIXTwoText']:m.text==='日本語'?['MPLUS1p-Regular']:['STIXTwoText','MPLUS1p-Regular'];
  check('font',m.fonts.every(f=>f.isCustomFont&&f.glyphCount>0)&&expected.every(n=>m.fonts.some(f=>f.postScriptName.startsWith(n))),m.fonts);
  assert.ok(Number.isFinite(m.ink.x)&&m.ink.w>0&&m.ink.h>0,'missing ink');
  const excess=overflow(m.span,m.ink);const max=Math.max(...Object.values(excess));summary.maxInkOverflow=Math.max(summary.maxInkOverflow,max);
  check('ink',max<=2/r.dpr,{excess,allowance:2/r.dpr});
  const near=m.search.filter(x=>Math.abs(x.w-m.span.w)<.25).sort((a,b)=>Math.abs(a.y-m.span.y)-Math.abs(b.y-m.span.y))[0];
  const delta=near?Math.max(...['x','y','w','h'].map(k=>Math.abs(near[k]-m.span[k]))):Infinity;
  summary.maxSearchDelta=Math.max(summary.maxSearchDelta,delta);check('search',delta<=.25,{near,span:m.span,delta});
 }}
 const pageText=['Hello','Hello','日本語','日本語','Hello日本語','Hello日本語'].join(' ');
 const expected=pageText+'\n\n'+pageText;
 assert.deepEqual(r.multiline.spans,Array(2).fill(['Hello','Hello','日本語','日本語','Hello日本語','Hello日本語']).flat());
 const selectedPage=['Hello','Hello','日本語','日本語','Hello日本語','Hello日本語'].join('');
 if(r.multiline.copy===expected&&r.multiline.prevented&&r.multiline.selected===selectedPage+'\n'+selectedPage)summary.checks.multipage++;else summary.findings.push({mode:r.mode,dpr:r.dpr,zoom:r.zoom,kind:'multipage',detail:r.multiline});
}
assert.equal(summary.runs,144);const json=JSON.stringify(summary,null,2);if(process.argv[3])await writeFile(process.argv[3],json,{flag:'wx'});console.log(json);
// Findings are research outcomes, not a blanket product PASS. Unexpected harness
// counts/invalid inputs throw above; nonzero exit reports unmet declared criteria.
if(summary.findings.length)process.exitCode=1;
