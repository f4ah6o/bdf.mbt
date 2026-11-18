// Original synthetic cases; no original customer/sample-derived material.
import assert from 'node:assert/strict';
import {readFile,mkdir,writeFile} from 'node:fs/promises';
import {resolve} from 'node:path';
import {spawnSync} from 'node:child_process';
import {createHash} from 'node:crypto';
const root=resolve(import.meta.dirname,'../../..');
const out=resolve(root,'_scratch/dxf-appearance-probe');
await mkdir(out,{recursive:true});
const hash=x=>createHash('sha256').update(x).digest('hex');
assert.equal(hash(await readFile(resolve(root,'node_modules/@bdfkit/convert-all/dist/converter.wasm'))),'6ec4ad1693bd5a51c5036a03826b290d0b42ac907e3d04bda525fbb68569ece5');
const generated=spawnSync('python3',['compat/dxf/appearance/generate.py',resolve(out,'inputs')],{cwd:root,encoding:'utf8',timeout:10000});
assert.equal(generated.status,0,generated.stderr);
const inputs=JSON.parse(await readFile(resolve(out,'inputs/inputs.json')));
assert.equal(inputs.length,47);
for(const[,file]of inputs)assert.ok((await readFile(file)).length<4096);
const reports=[];
async function run(label,list,{light=false,font=false}={}){
 for(let i=0;i<list.length;i+=16){
  const chunk=list.slice(i,i+16),dir=resolve(out,label+'-'+i);
  const child=spawnSync(process.execPath,['compat/dxf/investigation/compare.mjs'],{cwd:root,encoding:'utf8',timeout:120000,maxBuffer:1024*1024,env:{...process.env,DXF_INPUTS_JSON:JSON.stringify(chunk),DXF_OUTPUT_DIR:dir,DXF_AUDIT_LIGHT:light?'1':'0',DXF_FONT_FILE:font?process.env.DXF_FONT_FILE:''}});
  await writeFile(resolve(out,label+'-'+i+'.log'),child.stdout+'\n'+child.stderr);
  assert.equal(child.status,0,`${label} batch failed: ${child.error??child.stderr}`);
  for(const[name]of chunk){
   const r=JSON.parse(await readFile(resolve(dir,name+'.json')));
   const stable=y=>y.objects.map(o=>({paths:o.object.paths,fonts:o.object.fonts,commands:o.commands}));
   assert.deepEqual(stable(r.moon),stable(r.upstream),label+': '+name+' drawing/font state');
   assert.deepEqual(r.moon.glyphCalls,r.upstream.glyphCalls,label+': '+name+' canvas glyph calls');
   if(font){
    assert.equal(r.moon.fontStatus.status,'loaded');assert.equal(r.upstream.fontStatus.status,'loaded');
    assert.deepEqual(await readFile(resolve(dir,name+'-moon.png')),await readFile(resolve(dir,name+'-upstream.png')),name+' diagnostic fixed-font PNG');
   }
   reports.push({label,name,pass:true,input:r.input});
  }
 }
}
await run('normal',inputs);
await run('light',inputs.filter(([n])=>n.startsWith('aci-')),{light:true});
if(process.env.DXF_FONT_FILE)await run('font',inputs.slice(0,18),{font:true});
await writeFile(resolve(out,'verification.json'),JSON.stringify({reports,fixedFont:process.env.DXF_FONT_FILE?'executed':'not requested; not counted as PASS'},null,2));
console.log(`DXF appearance: ${reports.length} layered comparisons PASS; fixed font ${process.env.DXF_FONT_FILE?'executed':'not run'}`);
