// Compare actual Tc output to independent explicit glyph positions using Poppler.
// Build first: moon build compat/pdf_tracking --target js
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync,mkdirSync} from 'node:fs';
import {resolve} from 'node:path';
import {spawnSync} from 'node:child_process';
import {PNG} from 'pngjs';
import {tracking_fixture_pdf,tracking_export_pdf} from '../../_build/js/debug/build/compat/pdf_tracking/pdf_tracking.js';
const root=resolve(import.meta.dirname,'../..');
const out=resolve(root,'_scratch/pdf-tracking/pixels');mkdirSync(out,{recursive:true});
const font=readFileSync(resolve(root,'site/form/fonts/MPLUS1p-Regular.ttf'));
function render(name,pdf){const path=resolve(out,name+'.pdf');writeFileSync(path,pdf);const p=spawnSync('pdftoppm',['-r','144','-png','-singlefile',path,resolve(out,name)],{encoding:'utf8'});assert.equal(p.status,0,p.stderr||p.error);assert.equal(p.stderr,'');return PNG.sync.read(readFileSync(resolve(out,name+'.png')));}
const results=[];
for(let kind=0;kind<=17;kind++){
 const actualPdf=tracking_fixture_pdf(kind,false,font),refPdf=tracking_fixture_pdf(kind,true,font);
 const a=render(kind+'-actual',actualPdf),b=render(kind+'-reference',refPdf);
 assert.equal(a.width,b.width);assert.equal(a.height,b.height);
 let changed=0,ink=0;for(let i=0;i<a.data.length;i+=4){if(a.data[i]!==b.data[i]||a.data[i+1]!==b.data[i+1]||a.data[i+2]!==b.data[i+2]||a.data[i+3]!==b.data[i+3])changed++;if(a.data[i]<128)ink++;}
 assert.ok(ink>20);assert.equal(changed,0,`kind ${kind}: ${changed} pixels differ`);
 if(kind>=8 && kind<=10)assert.deepEqual(actualPdf,refPdf,'fixed-grid tracking must not alter cell placement or bytes');
 if(kind>=11){
   const text=spawnSync('pdftotext',[resolve(out,kind+'-actual.pdf'),'-'],{encoding:'utf8'});
   assert.equal(text.status,0);assert.equal(text.stderr,'');
   assert.ok(text.stdout.includes('AB') && text.stdout.includes('CD'),text.stdout);
   const stream=Buffer.from(actualPdf).toString('latin1');
   if(kind===16)assert.match(stream,/0\.000001[0-9]* Tc/);
   else assert.ok(!stream.includes(' Tc'));
 }
 results.push({kind,changed,ink});
}
// Optional end-to-end input: a DOCX conversion result supplied by the caller.
if(process.argv[2]){
 const bdf=readFileSync(resolve(process.argv[2]));const pdf=tracking_export_pdf(bdf,font);render('docx-tracking',pdf);
 const bbox=spawnSync('pdftotext',['-bbox',resolve(out,'docx-tracking.pdf'),'-'],{encoding:'utf8'});assert.equal(bbox.status,0,bbox.stderr);
 const words=[...bbox.stdout.matchAll(/<word xMin="([^"]+)"[^>]*>([^<]+)<\/word>/g)].map(m=>({x:Number(m[1]),text:m[2]}));
 const target=words.filter(w=>['漢','字','。'].includes(w.text));
 assert.equal(target.length,3,JSON.stringify(words));
 for(const [i,x] of [36,76,116].entries())assert.ok(Math.abs(target[i].x-x)<0.02,JSON.stringify(target));
 results.push({case:'DOCX-to-PDF',words:target});
}
writeFileSync(resolve(out,'results.json'),JSON.stringify(results,null,2)+'\n');console.log(JSON.stringify(results));
