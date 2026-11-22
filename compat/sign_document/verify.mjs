// Executable interoperability example. This script creates and uses only its
// own short-lived synthetic keys. It is not a production credential provider.
import assert from 'node:assert/strict';
import {createHash, X509Certificate} from 'node:crypto';
import {spawnSync} from 'node:child_process';
import {mkdtempSync, mkdirSync, chmodSync, readFileSync, rmSync, writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {inflateRawSync} from 'node:zlib';
import {signature_append, signature_verify, synthetic_bdf, empty_bdf} from '../../_build/js/debug/build/compat/sign_document/sign_document.js';

const [oracle, demo, out] = process.argv.slice(2);
assert.ok(oracle && demo && out && process.argv.length === 5,
  'usage: node verify.mjs PINNED_GO_ORACLE PINNED_DEMO_BDF NEW_OUTPUT_DIR');
const sha = v => createHash('sha256').update(v).digest('hex');
const demoBytes = readFileSync(demo);
assert.equal(sha(demoBytes),'04e5acccf489492187437295b69b93c48af4a3f08ac0157c4b9a2e336c6ad8ad');
assert.equal(demoBytes[24], 1, 'pinned demo has a raw-deflated manifest');
mkdirSync(out,{mode:0o700});
const keys = mkdtempSync(join(tmpdir(),'bdf-synthetic-cms-'));
const env = {PATH:process.env.PATH, LC_ALL:'C', OPENSSL_CONF:'/dev/null'};
function put(label, bytes) {
  const to = join(out,label);
  writeFileSync(to,bytes,{flag:'wx',mode:0o600});
  return to;
}
function run(binary,args,input) {
  const r = spawnSync(binary,args,{input,env,timeout:15_000,maxBuffer:8*1024*1024});
  assert.ifError(r.error);
  return r;
}
function expectRun(binary,args,input) {
  const r = run(binary,args,input);
  assert.equal(r.status,0,String(r.stderr).slice(0,1600));
  return r.stdout;
}
function openssl(args,input) {
  return expectRun('openssl',args,input);
}
function syntheticIdentity(label) {
  const cert = join(keys,label+'.pem'), key = join(keys,label+'.key');
  openssl(['req','-new','-newkey','rsa:2048','-nodes','-x509','-sha256','-days','1',
    '-subj','/CN=BDF synthetic '+label,'-keyout',key,'-out',cert]);
  chmodSync(key,0o600);
  return {cert,key,der:new X509Certificate(readFileSync(cert)).raw};
}

function storedManifest(input) {
  const start = Number(input.readBigUInt64LE(8)), length = Number(input.readBigUInt64LE(16));
  const raw = input.subarray(start,start+length);
  return JSON.parse((input[24]===1 ? inflateRawSync(raw):raw).toString());
}

function footer(input) {
  const footer = input.subarray(-16);
  assert.equal(footer.subarray(0,4).toString(),'bdfs');
  assert.equal(footer.readUInt16LE(4),1);
  const count = footer.readUInt16LE(6), size = Number(footer.readBigUInt64LE(8));
  const start = input.length-16-size;
  const entries = [];
  for (let i=start;i<input.length-16;) {
    const n = input.readUInt32LE(i);
    entries.push(input.subarray(i+4,i+4+n));
    i += n+4;
  }
  assert.equal(entries.length,count);
  return {body:input.subarray(0,start),entries};
}
function framed(body, entries) {
  const foot = Buffer.alloc(16);
  foot.write('bdfs');
  foot.writeUInt16LE(1,4);
  foot.writeUInt16LE(entries.length,6);
  const records = entries.flatMap(der => {
    const size = Buffer.alloc(4);
    size.writeUInt32LE(der.length);
    return [size,der];
  });
  foot.writeBigUInt64LE(BigInt(records.reduce((sum,b)=>sum+b.length,0)),8);
  return Buffer.concat([body,...records,foot]);
}
function assertRejected(bytes, code) {
  const result = signature_verify(bytes);
  assert.ok(result.startsWith('ERROR:'),result);
  if (code) assert.ok(result.includes(code),result);
}

try {
  const trusted = syntheticIdentity('trusted');
  const other = syntheticIdentity('separate');
  const signerPem = join(keys,'checked-signer.pem');
  const signCalls = [];
  globalThis.bdfSyntheticCms = {
    sign(payload) {
      signCalls.push(Buffer.from(payload));
      return openssl(['cms','-sign','-binary','-nodetach','-outform','DER','-md','sha256',
        '-nosmimecap','-signer',trusted.cert,'-inkey',trusted.key],payload);
    },
    verify(der) {
      const info = run('openssl',['cms','-cmsout','-print','-inform','DER'],der);
      if (info.status !== 0 ||
          !/^  contentType: pkcs7-signedData \(1\.2\.840\.113549\.1\.7\.2\)$/m.test(info.stdout.toString()) ||
          !/^ +eContentType: pkcs7-data \(1\.2\.840\.113549\.1\.7\.1\)$/m.test(info.stdout.toString()))
        return Buffer.alloc(0);
      // Explicit synthetic trust only: no default directory or trust store.
      rmSync(signerPem,{force:true});
      const checked = run('openssl',['cms','-verify','-verify_retcode','-binary','-inform','DER',
        '-CAfile',trusted.cert,'-no-CApath','-no-CAstore','-purpose','any','-signer',signerPem],der);
      if (checked.status !== 0) return Buffer.alloc(0);
      const signers = readFileSync(signerPem,'utf8').match(/-----BEGIN CERTIFICATE-----[\s\S]*?-----END CERTIFICATE-----/g) ?? [];
      if (signers.length !== 1 || !new X509Certificate(signers[0]).raw.equals(trusted.der))
        return Buffer.alloc(0);
      return checked.stdout;
    },
  };
  put('synthetic-trusted.pem',readFileSync(trusted.cert));
  put('synthetic-other.pem',readFileSync(other.cert));
  const goEmptyPath = join(out,'source-go-null-parts.bdf');
  expectRun(oracle,['empty',goEmptyPath]);
  const goEmpty = readFileSync(goEmptyPath);
  assert.equal(storedManifest(goEmpty).parts,null,'actual upstream nil parts representation');
  const empty = Buffer.from(empty_bdf());
  assert.deepEqual(storedManifest(empty).parts,[],'current product empty parts representation');
  const pieces = [
    {label:'demo',original:demoBytes},
    {label:'ordinary',original:Buffer.from(synthetic_bdf('作品ABC',Buffer.from('neutral first part')))},
    {label:'empty',original:empty},
    {label:'go-null-parts',original:goEmpty},
  ];
  const arms = [];
  const claimA = {role:'author',note:'合成文書の作成者'};
  const claimB = {role:'reviewer',note:'合成文書の確認者'};
  for (const {label,original} of pieces) {
    const source = put(label+'.bdf',original);
    assertRejected(original,'UnsignedDocument');
    const g1=join(out,label+'-g1.bdf'), g2=join(out,label+'-g2.bdf');
    expectRun(oracle,['sign',source,g1,trusted.key,trusted.cert,JSON.stringify(claimA)]);
    expectRun(oracle,['sign',g1,g2,trusted.key,trusted.cert,JSON.stringify(claimB)]);
    const go = readFileSync(g2), goPart = footer(go);
    assert.deepEqual(goPart.body,original);
    assert.deepEqual(JSON.parse(signature_verify(readFileSync(g1))),[claimA]);
    assert.deepEqual(JSON.parse(signature_verify(go)),[claimA,claimB]);
    assert.deepEqual(goPart.entries[0],footer(readFileSync(g1)).entries[0]);

    const m1=Buffer.from(signature_append(original,claimA.role,claimA.note));
    assert.ok(m1.length>original.length);
    const m2=Buffer.from(signature_append(m1,claimB.role,claimB.note));
    assert.ok(m2.length>m1.length);
    const m1file=put(label+'-m1.bdf',m1), m2file=put(label+'-m2.bdf',m2);
    const moonPart = footer(m2);
    const verifiedOne = JSON.parse(expectRun(oracle,['verify',m1file,trusted.cert]).toString());
    const verifiedTwo = JSON.parse(expectRun(oracle,['verify',m2file,trusted.cert]).toString());
    assert.deepEqual(verifiedOne.map(p=>p.claims),[claimA]);
    assert.deepEqual(verifiedTwo.map(p=>p.claims),[claimA,claimB]);
    assert.deepEqual(moonPart.body,original);
    assert.deepEqual(moonPart.entries[0],footer(m1).entries[0]);
    assert.deepEqual(verifiedTwo[1].previous,[sha(moonPart.entries[0])]);
    assert.deepEqual(JSON.parse(signature_verify(m2)),[claimA,claimB]);
    // Exact canonical payload bytes for identical claims and the same prior
    // chain. The DER signatures themselves naturally differ by signer tools.
    assert.deepEqual(globalThis.bdfSyntheticCms.verify(goPart.entries[0]),signCalls.at(-2));
    const gm=Buffer.from(signature_append(readFileSync(g1),claimB.role,claimB.note));
    assert.ok(gm.length>goPart.body.length);
    assert.deepEqual(globalThis.bdfSyntheticCms.verify(goPart.entries[1]),signCalls.at(-1));
    assert.deepEqual(JSON.parse(signature_verify(gm)),[claimA,claimB]);
    const attached = footer(gm);
    assert.deepEqual(attached.entries[0],goPart.entries[0]);
    const gmPath=put(label+'-go-then-moon.bdf',gm);
    const cross=JSON.parse(expectRun(oracle,['verify',gmPath,trusted.cert]).toString());
    assert.deepEqual(cross.map(x=>x.claims),[claimA,claimB]);
    assert.deepEqual(cross[1].previous,[sha(goPart.entries[0])]);

    assertRejected(framed(original,[moonPart.entries[1]]),'DocumentMismatch');
    assertRejected(framed(original,[moonPart.entries[1],moonPart.entries[0]]),'DocumentMismatch');
    assert.deepEqual(JSON.parse(signature_verify(framed(original,[moonPart.entries[0]]))),[claimA],
      'a valid older prefix is still valid, not proof of the latest chain');
    arms.push({label,originalSha256:sha(original),verifyCount:verifiedTwo.length,
      manifest:verifiedTwo[0].manifest,storedParts:verifiedTwo[0].parts});
  }

  const synthetic = pieces[1].original;
  const actual = footer(readFileSync(join(out,'ordinary-m2.bdf')));
  const wrongTitle = Buffer.from(synthetic_bdf('別のタイトル',Buffer.from('neutral first part')));
  const wrongPart = Buffer.from(synthetic_bdf('作品ABC',Buffer.from('ordinary revised part')));
  for (const body of [wrongTitle,wrongPart]) assertRejected(framed(body,actual.entries),'DocumentMismatch');
  const outside = join(out,'other-synthetic.bdf');
  expectRun(oracle,['sign',join(out,'ordinary.bdf'),outside,other.key,other.cert,JSON.stringify(claimA)]);
  assertRejected(readFileSync(outside),'VerificationProviderRejected');
  assert.notEqual(run(oracle,['verify',outside,trusted.cert]).status,0);
  assert.equal(run(oracle,['verify',outside,other.cert]).status,0);
  assert.equal(run(oracle,['verify',join(out,'ordinary-m2.bdf'),trusted.cert]).status,0);
  const fallbackVerify = globalThis.bdfSyntheticCms.verify;
  globalThis.bdfSyntheticCms.verify = () => Buffer.alloc(0);
  assertRejected(framed(synthetic,actual.entries),'VerificationProviderRejected');
  assert.equal(signature_append(synthetic,claimA.role,claimA.note).length,0);
  globalThis.bdfSyntheticCms.verify = fallbackVerify;
  assert.ok(arms[1].storedParts.length===2);
  assert.deepEqual(arms[2].storedParts,null,'Go writes nullable payload parts on an empty array manifest');
  assert.deepEqual(arms[3].storedParts,null,'Go writes nullable payload parts on a null manifest');
  assert.notEqual(arms[2].manifest,arms[3].manifest,'null vs empty array remains distinct in the signed manifest');
  console.log(JSON.stringify({arms, independentSyntheticRootsIsolated:true,
    openssl:openssl(['version']).toString().trim(),
    cases:['content change','manifest change','absent/reordered preceding signatures','known valid prefix',
      'unsigned','provider rejection','other test certificate rejected by explicit trust']},null,2));
} finally {
  delete globalThis.bdfSyntheticCms;
  rmSync(keys,{recursive:true,force:true});
}
