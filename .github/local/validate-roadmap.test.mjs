import test from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync, spawnSync } from 'node:child_process';
import { cpSync, mkdtempSync, mkdirSync, readFileSync, writeFileSync, renameSync, symlinkSync, rmSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';

const root = process.cwd();
const gitDir = execFileSync('git', ['rev-parse', '--absolute-git-dir'], { encoding: 'utf8' }).trim();
function fixture(fn) {
  const dir = mkdtempSync(join(tmpdir(), 'bdf-roadmap-test-'));
  try {
    for (const part of ['docs', 'issues']) cpSync(join(root, part), join(dir, part), { recursive: true });
    // Keep relative link targets available without copying product trees.
    for (const part of ['compat', 'conformance', 'convert', 'fixture', 'sign']) {
      symlinkSync(join(root, part), join(dir, part), 'junction');
    }
    const run = () => spawnSync(process.execPath, [join(root, '.github/local/validate-roadmap.mjs')], {
      cwd: dir, encoding: 'utf8',
      env: { ...process.env, GIT_DIR: gitDir, GIT_WORK_TREE: dir, ROADMAP_BASE: 'HEAD' },
    });
    fn(dir, run);
  } finally { rmSync(dir, { recursive: true, force: true }); }
}
test('roadmap covers archived issues with historical unchecked acceptance', () => fixture((dir, run) => {
  const archive = join(dir, 'issues/close/20261109-xdw-remaining-gaps.md');
  assert.match(readFileSync(archive, 'utf8'), /^Status: close$/m);
  assert.match(readFileSync(archive, 'utf8'), /^- \[ \]/m);
  const result = run();
  assert.equal(result.status, 0, result.stdout + result.stderr);
}));
test('done issue acceptance remains enforced after state-directory migration', () => fixture((dir, run) => {
  const file = join(dir, 'issues/done/20261109-native-recon.md');
  writeFileSync(file, readFileSync(file, 'utf8').replace('- [x]', '- [ ]'));
  const result = run();
  assert.equal(result.status, 1);
  assert.match(result.stderr, /done but has 1 unchecked acceptance item/);
}));
test('duplicate filenames across state directories are rejected', () => fixture((dir, run) => {
  const name = '20261109-native-recon.md';
  mkdirSync(join(dir, 'issues/doing'), { recursive: true });
  cpSync(join(dir, 'issues/done', name), join(dir, 'issues/doing', name));
  const result = run();
  assert.equal(result.status, 1);
  assert.match(result.stderr, /duplicate issue filename/);
}));
test('the archive directory requires close status', () => fixture((dir, run) => {
  const archive = join(dir, 'issues/close/20261109-xdw-remaining-gaps.md');
  writeFileSync(archive, readFileSync(archive, 'utf8').replace('Status: close', 'Status: superseded'));
  const result = run();
  assert.equal(result.status, 1);
  assert.match(result.stderr, /Status close and issues\/close must be used together/);
}));
test('close status requires the archive directory', () => fixture((dir, run) => {
  const name = '20261109-xdw-remaining-gaps.md';
  renameSync(join(dir, 'issues/close', name), join(dir, 'issues/open', name));
  const result = run();
  assert.equal(result.status, 1);
  assert.match(result.stderr, /Status close and issues\/close must be used together/);
}));
test('concrete references to missing archived issues are rejected', () => fixture((dir, run) => {
  const archive = join(dir, 'issues/close/20261109-xdw-remaining-gaps.md');
  const missing = 'issues/close/20261109-missing.md';
  writeFileSync(archive, readFileSync(archive, 'utf8') + '\n`' + missing + '`\n');
  const result = run();
  assert.equal(result.status, 1);
  assert.ok(result.stderr.includes('missing repo path ' + missing), result.stderr);
}));
