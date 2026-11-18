import test from 'node:test';
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { createHash } from 'node:crypto';
import { cp, lstat, mkdir, mkdtemp, readFile, readdir, rm, symlink, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';

const root=resolve(import.meta.dirname,'..');
const execute=(file,args,env={})=>new Promise((ok,fail)=>{const p=spawn(file,args,{cwd:root,env:{...process.env,...env},stdio:['ignore','pipe','pipe']});let output='';p.stdout.on('data',x=>output+=x);p.stderr.on('data',x=>output+=x);p.on('error',fail);p.on('close',code=>code===0?ok(output):fail(Error(`exit ${code}: ${output.slice(-4000)}`)));});
async function tree(path) {
  try {
    const info=await lstat(path);
    if(info.isDirectory()) return Object.fromEntries(await Promise.all((await readdir(path)).sort().map(async name=>[name,await tree(join(path,name))])));
    if(info.isFile()) return {sha256:createHash('sha256').update(await readFile(path)).digest('hex'),mtimeMs:info.mtimeMs};
    return {type:'other',mtimeMs:info.mtimeMs};
  } catch(error) {if(error.code==='ENOENT')return null;throw error;}
}

test('no-data build passes the site integration assertion and --check does not stage files', {timeout:180000}, async()=>{
  const tmp=await mkdtemp(join(tmpdir(),'bdf-no-data-test-'));
  try {
    await cp(join(root,'site'),join(tmp,'site'),{recursive:true});
    await rm(join(tmp,'site/benchmarks/bdfmbt.json'),{force:true});
    await rm(join(tmp,'site/benchmarks/bdfmbt-power.json'),{force:true});
    await mkdir(join(tmp,'_build'));
    for(const name of ['js','wasm-gc'])await symlink(join(root,'_build',name),join(tmp,'_build',name),'dir');
    await symlink(join(root,'node_modules'),join(tmp,'node_modules'),'dir');
    await symlink(join(root,'plugin'),join(tmp,'plugin'),'dir');
    await execute(process.execPath,[join(tmp,'site/build.mjs')]);
    const built=join(tmp,'_build/pages'), html=await readFile(join(built,'index.html'),'utf8');
    assert.match(html,/LibreOffice \+ Poppler/); assert.doesNotMatch(html,/bdf\.mbt の往復/);
    const result=await execute(process.execPath,[join(root,'site/test.mjs')],{BDF_SITE_ROOT:built,BDF_EXPECT_NO_BENCHMARK_DATA:'1',BDF_ONLY:'top page keeps upstream benchmarks'});
    assert.match(result,/ok   top page keeps upstream benchmarks/); assert.match(result,/all site tests passed/);
    // A stale built sample must never be used as the browser input.
    await writeFile(join(built,'samples/basic.docx'),'stale built bytes');
    const paths=[built,join(root,'site/benchmarks/fixtures'),join(root,'site/benchmarks/bdfmbt.json')];
    const before=await Promise.all(paths.map(tree));
    assert.equal(await tree(join(built,'benchmark-contract.mjs')),null);
    assert.equal(await tree(join(built,'benchmarks/fixtures')),null);
    const checked=await execute(process.execPath,[join(root,'site/benchmark.mjs'),'--check'],{BDF_BENCH_BUILT:built});
    assert.match(checked,/benchmark ok|no previous benchmark/);
    assert.deepEqual(await Promise.all(paths.map(tree)),before);
  } finally { await rm(tmp,{recursive:true,force:true}); }
});
