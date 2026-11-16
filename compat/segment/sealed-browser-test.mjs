// Exercise the Web Crypto segment writer with the upstream BDF reader.
// Requires: moon build browser --target js
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import { extname, resolve } from 'node:path';
import { chromium } from 'playwright';

const root = resolve(import.meta.dirname, '../..');
const fixtureText = await readFile(resolve(root, 'segment/upstream_fixture_wbtest.mbt'), 'utf8');
const fixture = Buffer.from(fixtureText.match(/const SEGMENT_UPSTREAM_INPUT : String = "([^"]+)"/)[1], 'base64');
const mime = { '.js': 'text/javascript', '.mjs': 'text/javascript', '.wasm': 'application/wasm' };
const server = createServer(async (req, res) => {
  if (req.url === '/') return res.writeHead(200, { 'content-type': 'text/html' }).end('<!doctype html><title>sealed segment</title>');
  if (req.url === '/fixture.bdf') return res.writeHead(200).end(fixture);
  try {
    const path = resolve(root, '.' + decodeURIComponent(new URL(req.url, 'http://localhost').pathname));
    if (!path.startsWith(root + '/')) return res.writeHead(403).end();
    res.writeHead(200, { 'content-type': mime[extname(path)] ?? 'application/octet-stream' }).end(await readFile(path));
  } catch { res.writeHead(404).end(); }
});
await new Promise((done, fail) => { server.once('error', fail); server.listen(0, '127.0.0.1', done); });
const browser = await chromium.launch({ headless: true });
try {
  const page = await browser.newPage();
  const errors = [];
  page.on('pageerror', error => errors.push(String(error)));
  await page.goto(`http://127.0.0.1:${server.address().port}/`);
  const result = await page.evaluate(async () => {
    const { BdfDocument, BufferSource } = await import('/node_modules/@bdfkit/core/dist/index.js');
    const { encrypt_bdf_segment_ecdh } = await import('/_build/js/debug/build/browser/browser.js');
    const data = new Uint8Array(await (await fetch('/fixture.bdf')).arrayBuffer());
    const keyPair = await crypto.subtle.generateKey({ name: 'ECDH', namedCurve: 'P-256' }, true, ['deriveKey']);
    const wrongPair = await crypto.subtle.generateKey({ name: 'ECDH', namedCurve: 'P-256' }, true, ['deriveKey']);
    const publicKey = new Uint8Array(await crypto.subtle.exportKey('raw', keyPair.publicKey));
    const hold = JSON.stringify([{ view: 'pages', from: 0, to: 3 }]);
    const first = await encrypt_bdf_segment_ecdh(data, publicKey, '', 0, 3, '');
    const second = await encrypt_bdf_segment_ecdh(data, publicKey, 'pages', 4, 3, hold);
    const secondAgain = await encrypt_bdf_segment_ecdh(data, publicKey, 'pages', 4, 3, hold);
    const defaults = await encrypt_bdf_segment_ecdh(data, publicKey, '', 6, 0, '');
    const open = bytes => BdfDocument.open(new BufferSource(bytes), { keyPair });
    const original = await BdfDocument.open(new BufferSource(data));
    const a = await open(first), b = await open(second);
    const defaultRange = (await open(defaults)).manifest.segment;
    const outer = await new BufferSource(second).manifest();
    const outerAgain = await new BufferSource(secondAgain).manifest();
    const originalPages = original.manifest.views[0].pages;
    const partHashes = doc => doc.manifest.parts.map(part => part.h);
    const firstParts = partHashes(a), secondParts = partHashes(b);
    const linked = await original.object(originalPages[3].layers[0].obj);
    const shared = linked.objects[0];
    const linksBefore = [a.manifest.views[0].pages.map(p => p.layers.length), b.manifest.views[0].pages.map(p => p.layers.length)];
    a.addSegment(b);
    const restored = await a.object(originalPages[3].layers[0].obj);
    const sharedObject = await a.object(restored.objects[0]);
    const rejected = async f => { try { await f(); return false; } catch { return true; } };
    const corrupt = second.slice();
    corrupt[corrupt.length - 1] ^= 1;
    const corruptRejected = await rejected(async () => {
      const doc = await open(corrupt);
      for (const part of doc.manifest.parts) await doc.part(part.h);
    });
    return {
      firstRange: a.manifest.segment,
      secondRange: b.manifest.segment,
      defaultRange,
      linksBefore,
      shared,
      sharedFirst: firstParts.includes(shared),
      sharedSecond: secondParts.includes(shared),
      restoredShared: restored.objects[0],
      sharedOps: sharedObject.ops.length,
      indexRemoved: !b.manifest.views[0].textIndex,
      firstSealed: new TextDecoder().decode(first).includes('segment oracle') === false,
      fresh: second.some((byte, index) => byte !== secondAgain[index]) || second.length !== secondAgain.length,
      freshEphemeralKey: outer.encryption.keys[0].epk !== outerAgain.encryption.keys[0].epk,
      wrongKey: await rejected(() => BdfDocument.open(new BufferSource(second), { keyPair: wrongPair })),
      corruptRejected,
      invalidPage: await rejected(() => encrypt_bdf_segment_ecdh(data, publicKey, '', 7, 3, '')),
      invalidHave: await rejected(() => encrypt_bdf_segment_ecdh(data, publicKey, '', 1, 3, JSON.stringify([{ view: 'pages', from: 6, to: 8 }]))),
      malformedHave: await rejected(() => encrypt_bdf_segment_ecdh(data, publicKey, '', 1, 3, '{}')),
      hugeHave: await rejected(() => encrypt_bdf_segment_ecdh(data, publicKey, '', 1, 3, ' '.repeat(65537))),
      invalidKey: await rejected(() => encrypt_bdf_segment_ecdh(data, new Uint8Array(65), '', 1, 3, '')),
      invalidPoint: await rejected(() => { const p = new Uint8Array(65); p[0] = 4; return encrypt_bdf_segment_ecdh(data, p, '', 1, 3, ''); }),
    };
  });
  assert.deepEqual(result.firstRange, { view: 'pages', from: 0, to: 3 });
  assert.deepEqual(result.secondRange, { view: 'pages', from: 3, to: 6 });
  assert.deepEqual(result.defaultRange, { view: 'pages', from: 0, to: 7 });
  assert.deepEqual(result.linksBefore, [[1,1,1,0,0,0,0], [0,0,0,1,1,1,0]]);
  assert.equal(result.sharedFirst, true);
  assert.equal(result.sharedSecond, false);
  assert.equal(result.restoredShared, result.shared);
  assert.ok(result.sharedOps > 0);
  for (const field of ['indexRemoved', 'firstSealed', 'fresh', 'freshEphemeralKey', 'wrongKey', 'corruptRejected', 'invalidPage', 'invalidHave', 'malformedHave', 'hugeHave', 'invalidKey', 'invalidPoint']) assert.equal(result[field], true, field);
  assert.deepEqual(errors, []);
  console.log('sealed ECDH segments: upstream reader, shared dependencies, fresh keys and rejection cases pass');
} finally { await browser.close(); await new Promise(done => server.close(done)); }
