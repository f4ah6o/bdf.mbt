import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { createHash } from 'node:crypto';
import { spawnSync } from 'node:child_process';
import {environmentEvidence,assertFresh} from './build-evidence.mjs';
const root = fileURLToPath(new URL('../../', import.meta.url));
export function buildCandidate() {
  const dir = path.join(root,'compat/xdw-corpus/generated');
  if (fs.existsSync(dir) && (fs.lstatSync(dir).isSymbolicLink() || fs.readdirSync(dir).some(n=>!n.endsWith('.mbt') && n!=='moon.pkg' && n!=='source-hashes.json' && n!=='build.json' && n!=='pkg.generated.mbti'))) throw Error('unsafe generated candidate directory');
  fs.mkdirSync(dir,{recursive:true});
  if(fs.readdirSync(dir).some(n=>fs.lstatSync(path.join(dir,n)).isSymbolicLink()))throw Error('symlink in generated candidate directory');
  const source=path.join(root,'convert/xdw'); const hashes={};
  const names=fs.readdirSync(source).filter(n=>n.endsWith('.mbt')&&!n.endsWith('test.mbt')).concat('moon.pkg');
  for(const name of names){const bytes=fs.readFileSync(path.join(source,name));hashes[name]=createHash('sha256').update(bytes).digest('hex');fs.writeFileSync(path.join(dir,name),bytes);}
  for(const name of fs.readdirSync(dir)){if(name.endsWith('.mbt')&&!names.includes(name)&&name!=='corpus_probe.mbt')fs.unlinkSync(path.join(dir,name));}
  fs.writeFileSync(path.join(dir,'moon.pkg'),fs.readFileSync(path.join(source,'moon.pkg'),'utf8').replace(/supported_targets\s*=\s*"[^"]*"/,'supported_targets = "js"')+'\npkgtype(kind: "foreign_library")\n');
  const bridge=fs.readFileSync(path.join(root,'compat/xdw-corpus/probe.mbt.txt'));hashes['corpus_probe.mbt']=createHash('sha256').update(bridge).digest('hex');fs.writeFileSync(path.join(dir,'corpus_probe.mbt'),bridge);
  fs.writeFileSync(path.join(dir,'source-hashes.json'),JSON.stringify(hashes,null,2));
  const p=spawnSync('moon',['build','compat/xdw-corpus/generated','--target','js'],{cwd:root,encoding:'utf8',timeout:180000,maxBuffer:16*1024*1024});
  if(p.error||p.status!==0)throw Error(`candidate build failed: ${p.error?.message??p.stderr}`);
  const binary=path.join(root,'_build/js/debug/build/compat/xdw-corpus/generated/generated.js');
  fs.writeFileSync(path.join(dir,'build.json'),JSON.stringify({environment:environmentEvidence(),sources:hashes,binarySha256:createHash('sha256').update(fs.readFileSync(binary)).digest('hex')},null,2));
  return candidateEvidence();
}
export function candidateEvidence(){
  const info=JSON.parse(fs.readFileSync(path.join(root,'compat/xdw-corpus/generated/build.json'),'utf8'));
  assertFresh(info.environment,environmentEvidence());
  const expected=fs.readdirSync(path.join(root,'convert/xdw')).filter(n=>n.endsWith('.mbt')&&!n.endsWith('test.mbt')).concat('moon.pkg','corpus_probe.mbt').sort();
  if(JSON.stringify(Object.keys(info.sources).sort())!==JSON.stringify(expected))throw Error('candidate source inventory changed');
  for(const [name,hash] of Object.entries(info.sources)){
    const file=name==='corpus_probe.mbt'?path.join(root,'compat/xdw-corpus/probe.mbt.txt'):path.join(root,'convert/xdw',name);
    if(createHash('sha256').update(fs.readFileSync(file)).digest('hex')!==hash)throw Error('candidate source changed since build');
  }
  if(createHash('sha256').update(fs.readFileSync(path.join(root,'_build/js/debug/build/compat/xdw-corpus/generated/generated.js'))).digest('hex')!==info.binarySha256)throw Error('candidate binary changed since build');
  return info;
}
if(process.argv[1]===fileURLToPath(import.meta.url)){try{console.log(JSON.stringify(buildCandidate()));}catch(e){console.error(e.message);process.exitCode=1;}}
