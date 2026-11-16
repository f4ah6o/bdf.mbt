import assert from 'node:assert/strict';
import { test } from 'node:test';
import { resolve } from 'node:path';
import { increases, summarizeWarnings } from './moon-warnings.mjs';

const root = resolve('/tmp/project');
const diagnostic = (path, message) => JSON.stringify({ $message_type: 'diagnostic', level: 'warning', path, message });
const finish = 'Finished. moon: ran 1 tasks, now up to date (4 warnings, 0 errors)';

test('counts repository warning classes and excludes dependencies', () => {
  const log = [diagnostic(`${root}/core/a.mbt`, 'Warning (unused_value): x'),
    diagnostic('core/b.mbt', 'Warning (unused_value): y'),
    diagnostic(`${root}/.mooncakes/pkg/a.mbt`, 'Warning (deprecated): z'),
    diagnostic('/tmp/outside/a.mbt', 'Warning (deprecated): z'), finish].join('\n');
  assert.deepEqual(summarizeWarnings(log, root), { unused_value: 2 });
});

test('fails closed for incomplete or malformed diagnostics', () => {
  assert.throws(() => summarizeWarnings('', root), /successful moon check/);
  assert.throws(() => summarizeWarnings(`{broken\n${finish}`, root), /invalid JSON/);
  assert.throws(() => summarizeWarnings(`${diagnostic('core/a.mbt', 'unexpected')}\n${finish}`, root), /unrecognized/);
  assert.throws(() => summarizeWarnings(finish, root), /expected 4 JSON warnings/);
});

test('flags a new warning class and increases, but not decreases', () => {
  assert.deepEqual(increases({ a: 2, b: 1, c: 1 }, { a: 1, b: 2 }), [
    { kind: 'a', before: 1, after: 2 }, { kind: 'c', before: 0, after: 1 },
  ]);
  assert.throws(() => increases({ a: 1 }, { a: -1 }), /invalid baseline/);
});
