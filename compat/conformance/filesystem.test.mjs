import assert from 'node:assert/strict';
import { mkdtempSync, mkdirSync, writeFileSync, symlinkSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { test } from 'node:test';
import * as bridge from '../../_build/js/debug/build/compat/conformance/conformance.js';
import { reader, writeReference } from './filesystem.mjs';

test('real public API write/read/hash roundtrip retains all reference expectations', () => {
  const root = mkdtempSync(join(tmpdir(), 'bdf-suite-test-'));
  try {
    const dir = join(root, 'output');
    const result = writeReference(bridge, dir);
    assert.equal(result.records.length, 249);
    assert.equal(result.matches, 235);
    assert.equal(result.differences, 13);
    assert.equal(result.records.at(-1).path, 'suite.json');
    assert.throws(() => writeReference(bridge, dir), /exist/i);
    assert.throws(() => bridge.read_compare(() => { throw Error('read callback failure'); }), /read callback failure/);
    assert.throws(() => bridge.write_reference(() => { throw Error('write callback failure'); }), /write callback failure/);
  } finally { rmSync(root, { recursive:true, force:true }); }
});
test('physical reader refuses traversal, symlinks, nonfiles and oversized manifests', () => {
  const root = mkdtempSync(join(tmpdir(), 'bdf-suite-safety-'));
  try {
    mkdirSync(join(root,'inputs'));
    writeFileSync(join(root,'real'), 'ok');
    symlinkSync(join(root,'real'),join(root,'inputs','link.bin'));
    const read = reader(root);
    for (const path of ['../real','/etc/passwd','inputs/../real','inputs/a\\b.bin']) assert.throws(() => read(path), /unsafe/);
    assert.throws(() => read('inputs/link.bin'));
    mkdirSync(join(root,'inputs','directory.bin'));
    assert.throws(() => read('inputs/directory.bin'), /type limit/);
    writeFileSync(join(root,'suite.json'), Buffer.alloc(4194305));
    assert.throws(() => read('suite.json'), /size/);
    symlinkSync(root,join(root,'alias'));
    assert.throws(() => reader(join(root,'alias')), /symlink/);
  } finally { rmSync(root,{recursive:true,force:true}); }
});
