// Independently decode the fixed rows used by the MoonBit test. Install the
// fixed oracle outside the repository, then set NODE_PATH to its node_modules:
// npm install --prefix /tmp/bdf-code93-oracle --no-save --ignore-scripts @zxing/library@0.21.3
// NODE_PATH=/tmp/bdf-code93-oracle/node_modules node scripts/verify-code93-oracle.cjs
const fs = require('node:fs');
const path = require('node:path');
const Reader = require('@zxing/library/cjs/core/oned/Code93Reader').default;
const BitArray = require('@zxing/library/cjs/core/common/BitArray').default;
const source = fs.readFileSync(path.join(__dirname, '../image/barcode/code93_full_ascii_wbtest.mbt'), 'utf8');
const fixture = source.split('let expected : Array[String] = [')[1]?.split('  ]')[0];
if (!fixture) throw Error('Oracle rows not found');
const rows = [...fixture.matchAll(/"([01]+)"/g)].map(match => match[1]);
const mixed = source.match(/let mixed = [^\n]+\n  assert_eq\([\s\S]*?\n    "([01]+)"/);
if (rows.length !== 128 || !mixed) throw Error('Incorrect number of oracle rows');
rows.push(mixed[1]);
for (let i = 0; i < rows.length; i++) {
  const padded = '0000000000' + rows[i] + '0000000000';
  const bits = new BitArray(padded.length);
  [...padded].forEach((bit, n) => { if (bit === '1') bits.set(n); });
  const actual = new Reader().decodeRow(0, bits, null).getText();
  const expected = i === 128 ? 'aA0*\n\0\x7f -$%/+Zz' : String.fromCharCode(i);
  if (actual !== expected) throw Error(`Row ${i}: decoded ${JSON.stringify(actual)}`);
}
console.log('ZXing decoded 129/129 rows including C/K checksums');
