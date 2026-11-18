// Trusted, local synthetic inputs. Use an external wall/memory limit.
import {readFile,writeFile,mkdir,lstat} from 'node:fs/promises';
import {resolve} from 'node:path';
import {pathToFileURL} from 'node:url';
import {createHash} from 'node:crypto';
const [bridge,input,out]=process.argv.slice(2);
if (!out) throw new Error('usage: run.mjs BRIDGE_MODULE INPUT_DIRECTORY NEW_OUTPUT_DIRECTORY');
const source=await readFile(bridge);
const api=await import(pathToFileURL(resolve(bridge)).href);
await mkdir(out); // Exclusive: never overwrite a previous comparison.
const records=[];
for(const kind of ['bar','line','pie']) for(const ext of ['pptx','xlsx']) {
 const name=`${kind}.${ext}`,path=resolve(input,name),info=await lstat(path);
 if(!info.isFile()||info.size>16*1024*1024) throw new Error('regular input at most 16 MiB required');
 const bytes=await readFile(path),data=api[`convert_${ext}`](new Uint8Array(bytes));
 if(data.length>32*1024*1024)throw new Error('output byte bound');
 await writeFile(resolve(out,name+'.bdf'),data,{flag:'wx'});
 records.push({name,inputSha256:createHash('sha256').update(bytes).digest('hex'),outputSha256:createHash('sha256').update(data).digest('hex')});
}
await writeFile(resolve(out,'run.json'),JSON.stringify({bridgeSha256:createHash('sha256').update(source).digest('hex'),records},null,2)+'\n',{flag:'wx'});
