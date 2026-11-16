// Summarize structured MoonBit diagnostics for this checkout. Plain-text
// package-manifest warnings are reported separately by moon and are not in
// the compiler's JSON diagnostic stream.
import { readFileSync } from 'node:fs';
import { isAbsolute, relative, resolve, sep } from 'node:path';
import { pathToFileURL } from 'node:url';

export function summarizeWarnings(log, root) {
  const summary = /^Finished\. moon:.*\((\d+) warnings, 0 errors\)/m.exec(log);
  if (!summary) {
    throw new Error('log does not contain a successful moon check summary');
  }
  const counts = {};
  let observed = 0;
  for (const line of log.split(/\r?\n/)) {
    if (!line.startsWith('{')) continue;
    let event;
    try { event = JSON.parse(line); } catch { throw new Error('invalid JSON diagnostic'); }
    if (event.$message_type !== 'diagnostic' || event.level !== 'warning') continue;
    observed++;
    if (typeof event.path !== 'string' || typeof event.message !== 'string') {
      throw new Error('warning is missing its path or message');
    }
    const file = relative(root, isAbsolute(event.path) ? event.path : resolve(root, event.path));
    if (file === '..' || file.startsWith('..' + sep) || isAbsolute(file) ||
        file.split(sep).some(part => part === '.mooncakes' || part === '_build' || part === '_scratch')) continue;
    const match = /^Warning \(([^)]+)\):/.exec(event.message);
    if (!match) throw new Error(`unrecognized warning: ${event.message}`);
    counts[match[1]] = (counts[match[1]] ?? 0) + 1;
  }
  if (observed !== Number(summary[1])) {
    throw new Error(`expected ${summary[1]} JSON warnings, found ${observed}`);
  }
  return Object.fromEntries(Object.entries(counts).sort(([a], [b]) => a.localeCompare(b)));
}

export function increases(current, baseline) {
  return Object.keys(current).sort().flatMap(key => {
    const previous = baseline[key] ?? 0;
    if (!Number.isSafeInteger(previous) || previous < 0) throw new Error(`invalid baseline count for ${key}`);
    return current[key] > previous ? [{ kind: key, before: previous, after: current[key] }] : [];
  });
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  try {
    const [, , logPath, baselinePath, ...extra] = process.argv;
    if (!logPath || extra.length) throw new Error('usage: node moon-warnings.mjs LOG [BASELINE.json]');
    const counts = summarizeWarnings(readFileSync(logPath, 'utf8'), process.cwd());
    const result = { counts };
    if (baselinePath) {
      const baseline = JSON.parse(readFileSync(baselinePath, 'utf8'));
      if (!baseline || !baseline.counts || typeof baseline.counts !== 'object' || Array.isArray(baseline.counts)) throw new Error('baseline must contain counts');
      result.increases = increases(counts, baseline.counts);
    }
    console.log(JSON.stringify(result, null, 2));
    if (result.increases?.length) process.exitCode = 1;
  } catch (error) {
    console.error(error.message);
    process.exitCode = 2;
  }
}
