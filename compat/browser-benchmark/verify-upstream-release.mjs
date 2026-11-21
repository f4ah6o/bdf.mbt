// Use an existing Sigstore JS verifier; this command does not install anything.
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {createRequire} from 'node:module';
import {homedir} from 'node:os';
import {readFile} from 'node:fs/promises';
import {join,resolve} from 'node:path';

const [verifiedInputs, sigstorePath, trustedRootCache] = process.argv.slice(2);
assert.ok(verifiedInputs&&sigstorePath&&trustedRootCache,
  'usage: verify-upstream-release.mjs METADATA_DIR EXISTING_SIGSTORE_MODULE NEW_TRUST_CACHE_DIR');
const {createVerifier}=createRequire(import.meta.url)(resolve(sigstorePath));
const root='https://github.com/shibukawa/bdf';
const workflow={ref:'refs/tags/v0.2.1',repository:root,path:'.github/workflows/publish.yml'};
const source='4f9af52dca60be1eb0daade39f7dc41d6a1fe431';
const run=root+'/actions/runs/40609234630/attempts/1';
const read=async path=>JSON.parse(await readFile(join(verifiedInputs,path),'utf8'));
const lock=JSON.parse(await readFile(new URL('../../package-lock.json',import.meta.url),'utf8')).packages;
const sigstore=await createVerifier({
  certificateIdentityURI:root+'/'+workflow.path+'@'+workflow.ref,
  certificateIssuer:'https://token.actions.githubusercontent.com',
  tlogThreshold:1,ctLogThreshold:1,timeout:10000,retry:0,tufCachePath:resolve(trustedRootCache),
});
for(const name of ['convert','convert-all']){
  const packageName='@bdfkit/'+name;
  const registry=await read(name+'.json');
  const {attestations}=await read(name+'-attestation.json');
  const [signed]=attestations.filter(x=>x.predicateType==='https://slsa.dev/provenance/v1');
  assert.ok(signed,'no signed SLSA v1 statement');
  await sigstore.verify(signed.bundle);
  const stmt=JSON.parse(Buffer.from(signed.bundle.dsseEnvelope.payload,'base64'));
  assert.equal(stmt.predicateType,'https://slsa.dev/provenance/v1');
  assert.equal(registry.name,packageName);
  assert.equal(registry.version,'0.2.1');
  assert.equal(registry.gitHead,source);
  assert.equal(registry.dist.integrity,lock['node_modules/'+packageName].integrity);
  const sha=Buffer.from(registry.dist.integrity.replace(/^sha512-/,''),'base64').toString('hex');
  const tar=join(homedir(),'.npm/_cacache/content-v2/sha512',sha.slice(0,2),sha.slice(2,4),sha.slice(4));
  assert.equal(createHash('sha512').update(await readFile(tar)).digest('hex'),sha);
  assert.deepEqual(stmt.subject,[{name:'pkg:npm/%40bdfkit/'+name+'@0.2.1',digest:{sha512:sha}}]);
  assert.deepEqual(stmt.predicate.buildDefinition.externalParameters.workflow,workflow);
  assert.ok(stmt.predicate.buildDefinition.resolvedDependencies.some(d=>d.uri==='git+'+root+'@'+workflow.ref && d.digest.gitCommit===source));
  assert.equal(stmt.predicate.runDetails.metadata.invocationId,run);
  console.log(JSON.stringify({package:packageName,version:'0.2.1',source,run,workflow,sha512:sha}));
}
