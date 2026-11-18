import { readFileSync, writeFileSync } from 'node:fs';
const [candidatePath, outputPath] = process.argv.slice(2);
if (!candidatePath || !outputPath) throw Error('usage: compare.mjs CANDIDATE_REPORT NEW_REPORT');
const oracle = JSON.parse(readFileSync(new URL('./oracle.json', import.meta.url), 'utf8'));
const candidate = JSON.parse(readFileSync(candidatePath, 'utf8'));
if (!Array.isArray(candidate) || candidate.length !== oracle.length) throw Error('case coverage differs');
const seen = new Set(), results = [];
function normalized(value) {
  if (Array.isArray(value)) return value.map(normalized);
  if (value && typeof value === 'object') return Object.fromEntries(Object.keys(value).filter(k => k !== 'message' && !(['views', 'reads'].includes(k) && Array.isArray(value[k]) && value[k].length === 0)).sort().map(k => [k, normalized(value[k])]));
  return value;
}
function observation(value, kind) {
  const object = v => v !== null && typeof v === 'object' && !Array.isArray(v);
  const count = v => Number.isSafeInteger(v) && v >= 0;
  const verdict = v => v === 'ok' || v === 'error';
  if (!object(value)) throw Error('missing or invalid observation');
  const phase = kind === 'single' ? 'open' : 'decode';
  if (!verdict(value[phase])) throw Error('missing or invalid observation verdict');
  if ('message' in value && typeof value.message !== 'string') throw Error('invalid observation message');
  if (value[phase] === 'error') return;
  if (kind === 'single') {
    if (!count(value.parts)) throw Error('missing or invalid part count');
    for (const key of ['locked', 'allParts']) if (key in value && typeof value[key] !== 'boolean') throw Error('invalid observation flag');
    if (!Array.isArray(value.views) || value.views.some(v => !object(v) || typeof v.id !== 'string' || typeof v.kind !== 'string' || !count(v.pages))) throw Error('invalid view observation');
    if ('reads' in value && (!Array.isArray(value.reads) || value.reads.some(r => !object(r) || typeof r.h !== 'string' || !verdict(r.read) || (r.read === 'ok' && !count(r.size))))) throw Error('invalid read observation');
    // observe(single) lists every read outcome for <=8 parts, including
    // failures; a missing list must not become an interoperability difference.
    const reads = value.reads ?? [];
    if (value.parts <= 8) {
      if (!Array.isArray(value.reads) || reads.length !== value.parts || value.allParts === true) throw Error('incomplete part-read coverage');
    } else if (value.allParts === true) {
      if (reads.length !== 0) throw Error('inconsistent all-parts observation');
    } else if (reads.length === 0 || reads.some(r => r.read !== 'error') || reads.length > value.parts) {
      throw Error('missing or invalid failed-part coverage');
    }
  } else if (kind === 'object') {
    if (!verdict(value.walk) || !count(value.instructions)) throw Error('missing object walk observation');
  } else if (kind === 'paths') {
    if (!count(value.paths)) throw Error('missing path count');
  } else throw Error('unknown observation kind');
}
for (const expected of oracle) {
  const rows = candidate.filter(row => row.id === expected.id);
  if (rows.length !== 1 || seen.has(expected.id)) throw Error('duplicate or missing case');
  seen.add(expected.id);
  const actual = rows[0];
  if (actual.kind !== expected.kind || actual.sha256 !== expected.sha256 || actual.size !== expected.size) throw Error('input identity differs');
  observation(actual.actual, expected.kind);
  const matches = JSON.stringify(normalized(expected.expected)) === JSON.stringify(normalized(actual.actual));
  results.push({ id: expected.id, matches, expected: expected.expected, actual: actual.actual });
}
const matches = results.filter(r => r.matches).length;
const report = { reference: 'a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22', matches, differences: results.length - matches, results };
writeFileSync(outputPath, JSON.stringify(report, null, 2) + '\n', { flag: 'wx' });
console.log(JSON.stringify({ cases: results.length, matches, differences: results.length - matches }));
