import { readFileSync, writeFileSync, statSync } from 'node:fs';
import { join } from 'node:path';
import { createHash } from 'node:crypto';
import { observe_json } from '../../../_build/js/debug/build/compat/conformance/conformance.js';
const dir=process.argv[2], out=process.argv[3];
if(!dir || !out) throw Error('usage: run.mjs INPUT_DIRECTORY NEW_REPORT');
const manifest=JSON.parse(readFileSync(join(dir,'manifest.json'),'utf8'));
if(!Array.isArray(manifest)||manifest.length>64)throw Error('bounded synthetic manifest required');
const results=[];
for(const row of manifest){
 if(!/^[a-z0-9-]+\.bin$/.test(row.input))throw Error('invalid input name');
 if(!Number.isInteger(row.size)||row.size<0||row.size>4096)throw Error('synthetic input limit');
 const path=join(dir,row.input), stat=statSync(path);
 if(!stat.isFile()||stat.size!==row.size)throw Error('synthetic input size/type drift');
 const bytes=readFileSync(path);
 if(bytes.length!==row.size || createHash('sha256').update(bytes).digest('hex')!==row.sha256)throw Error('input drift');
 const actual=JSON.parse(observe_json(row.kind,bytes));
 // The public observer omits empty collections. Evidence reports materialize
 // them, so deletion of a nonempty collection cannot masquerade as emptiness.
 if(row.kind==='single' && actual.open==='ok') {
  actual.views ??= [];
  if(actual.parts<=8) actual.reads ??= [];
 }
 results.push({...row,actual});
}
writeFileSync(out,JSON.stringify(results,null,2)+'\n',{flag:'wx'});
console.log(JSON.stringify({cases:results.length}));
