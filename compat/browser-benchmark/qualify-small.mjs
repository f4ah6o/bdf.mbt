// Reuse the frozen measurement runner's qualification arm for the original
// small profile. This never runs its timing or PSS branches.
import assert from 'node:assert/strict';
import {createHash, randomUUID} from 'node:crypto';
import {spawnSync} from 'node:child_process';
import {readFile, rm, writeFile} from 'node:fs/promises';

const args=process.argv.slice(2);
assert.equal(args.length,4,'usage: qualify-small.mjs OUTPUT RENDERER_DIR MOON_VERSION_TXT RUNTIME_SHA');
const file=new URL('./run.mjs',import.meta.url);
let text=await readFile(file,'utf8');
assert.equal(createHash('sha256').update(text).digest('hex'),
  'c4bfc287ac97a37991b4c7d8482382fa779255e409f29aa0297ecf16f66cfb8b','frozen runner differs');
const replace=(before,after)=>{
  assert.equal(text.split(before).length,2,'qualifier hook changed');
  text=text.replace(before,after);
};
replace('const [output, rendererDir, moonEvidence, runtimeBase, tier, action] = process.argv.slice(2);',
  "const [output, rendererDir, moonEvidence, runtimeBase, action] = process.argv.slice(2);\nconst tier = undefined;\nassert.equal(action,'qualify');");
replace("assert.ok(action===undefined || (tier && action==='qualify'));",
  "assert.equal(action,'qualify');");
replace('    if(tier){\n      const sides={};','    if(action){\n      const sides={};');
replace('        requireImageGeometry(sides,cases[file].plan);',
  "        assert.deepEqual(sides.go.ink,sides.moon.ink,'small sentinel counts differ');");
replace('    if(action||admissions[file]?.admitted===false)continue;', '    continue;');
const temporary=new URL('./.small-qualifier-'+randomUUID()+'.mjs',import.meta.url);
const path=decodeURIComponent(temporary.pathname);
await writeFile(temporary,text,{flag:'wx'});
try {
  const runner=spawnSync(process.execPath,[path,...args,'qualify'],{stdio:'inherit',timeout:120_000,killSignal:'SIGTERM'});
  if(runner.error)throw runner.error;
  assert.equal(runner.status,0,'qualification process failed');
  const result=JSON.parse(await readFile(args[0],'utf8'));
  assert.equal(result.qualificationOnly,true);
  assert.equal(result.rows.length,0,'small preflight wrote measurements');
  assert.equal(Object.keys(result.admissions).length,3);
  assert.ok(Object.values(result.admissions).every(row=>row.admitted===true),'a small input failed qualification');
} finally {
  await rm(temporary);
}
