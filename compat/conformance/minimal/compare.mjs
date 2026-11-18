import { readFileSync, writeFileSync } from 'node:fs';
const [candidatePath, outputPath] = process.argv.slice(2);
if (!candidatePath || !outputPath) throw Error('usage: compare.mjs CANDIDATE_REPORT NEW_REPORT');
const oracle = JSON.parse(readFileSync(new URL('./oracle.json', import.meta.url), 'utf8'));
const candidate = JSON.parse(readFileSync(candidatePath, 'utf8'));
if (!Array.isArray(candidate) || candidate.length !== oracle.length) throw Error('case coverage differs');
const seen = new Set(), results = [];
function normalized(value) {
  if (Array.isArray(value)) return value.map(normalized);
  if (value && typeof value === 'object') return Object.fromEntries(Object.keys(value).filter(k => k !== 'message').sort().map(k => [k, normalized(value[k])]));
  return value;
}
for (const expected of oracle) {
  const rows = candidate.filter(row => row.id === expected.id);
  if (rows.length !== 1 || seen.has(expected.id)) throw Error('duplicate or missing case');
  seen.add(expected.id);
  const actual = rows[0];
  if (actual.kind !== expected.kind || actual.sha256 !== expected.sha256 || actual.size !== expected.size) throw Error('input identity differs');
  const matches = JSON.stringify(normalized(expected.expected)) === JSON.stringify(normalized(actual.actual));
  results.push({ id: expected.id, matches, expected: expected.expected, actual: actual.actual });
}
const matches = results.filter(r => r.matches).length;
const report = { reference: 'a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22', matches, differences: results.length - matches, results };
writeFileSync(outputPath, JSON.stringify(report, null, 2) + '\n', { flag: 'wx' });
console.log(JSON.stringify({ cases: results.length, matches, differences: results.length - matches }));
