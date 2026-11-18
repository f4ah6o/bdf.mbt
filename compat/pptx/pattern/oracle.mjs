import { readFile } from 'node:fs/promises';
import { createHash } from 'node:crypto';

// @bdfkit/convert-all 0.2.1; independently verified distribution fingerprint.
export const ORACLE_SHA256 = '6ec4ad1693bd5a51c5036a03826b290d0b42ac907e3d04bda525fbb68569ece5';
export async function verifyOracle(path) {
  const bytes = await readFile(path); // Missing input must fail before starting a browser.
  const actual = createHash('sha256').update(bytes).digest('hex');
  if (actual !== ORACLE_SHA256) throw new Error(`PPTX oracle SHA-256 mismatch: expected ${ORACLE_SHA256}, got ${actual}`);
  return actual;
}
