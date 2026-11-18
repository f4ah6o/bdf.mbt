import assert from 'node:assert/strict';
import { test } from 'node:test';
import { mkdtemp, writeFile, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { verifyOracle } from './oracle.mjs';

test('missing and mismatched oracle files are rejected', async () => {
  const dir = await mkdtemp(join(tmpdir(), 'pptx-oracle-'));
  try {
    await assert.rejects(verifyOracle(join(dir, 'missing.wasm')), { code: 'ENOENT' });
    const file = join(dir, 'wrong.wasm');
    await writeFile(file, 'synthetic wrong oracle bytes');
    await assert.rejects(verifyOracle(file), /PPTX oracle SHA-256 mismatch/);
  } finally {
    await rm(dir, { recursive: true, force: true });
  }
});
