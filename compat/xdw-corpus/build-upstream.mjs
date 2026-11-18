// Explicit, reviewed-source, offline build. Never clones or fetches dependencies.
import fs from 'node:fs';import path from 'node:path';import {spawnSync} from 'node:child_process';import {fileURLToPath} from 'node:url';import {sha256} from './compare.mjs';
export const upstreamCommit='cdc5be54cda640f5e81ae5aa4c034c0d8e2de9ca';
export const lockSha256='0923a03e0dbafb92aba42513c585005126c5824be1a0e917aa21a91bc4f70cbd';
const root=fileURLToPath(new URL('../../',import.meta.url));
export function provenance(source,binary){
  const git=(...args)=>{const r=spawnSync('git',['-C',source,...args],{encoding:'utf8'});if(r.status!==0)throw Error('cannot verify upstream checkout');return r.stdout.trim();};
  if(git('rev-parse','HEAD')!==upstreamCommit||git('status','--porcelain','--untracked-files=no'))throw Error('upstream revision differs or tracked source is dirty');
  if(sha256(fs.readFileSync(path.join(source,'engine/Cargo.lock')))!==lockSha256)throw Error('upstream lockfile mismatch');
  return {upstreamCommit,lockSha256,binarySha256:sha256(fs.readFileSync(binary)),source:path.resolve(source),builtAt:new Date().toISOString()};
}
if(process.argv[1]===fileURLToPath(import.meta.url)){
  try{
    const source=path.resolve(process.argv[2]??'');if(!process.argv[2])throw Error('usage: node build-upstream.mjs APPROVED_PINNED_SOURCE');
    const target=path.join(root,'_scratch/xdw-corpus/rust-target');
    // Check the source and lock before any build script can execute.
    const placeholder=path.join(source,'engine/Cargo.lock');provenance(source,placeholder);
    const r=spawnSync('cargo',['build','--locked','--offline','-p','ezpzxdw-cli','--target-dir',target],{cwd:path.join(source,'engine'),encoding:'utf8',timeout:180000,maxBuffer:32*1024*1024});
    if(r.error||r.status!==0)throw Error(`offline build failed: ${r.error?.message??r.stderr}`);
    const binary=path.join(target,'debug/ezpzxdw');const p=provenance(source,binary);fs.writeFileSync(binary+'.provenance.json',JSON.stringify(p,null,2)+'\n');console.log(binary);
  }catch(e){console.error(e.message);process.exitCode=1;}
}
