// Explicit Node.js adapter: pure MoonBit APIs do not themselves access disk.
import { constants, closeSync, fstatSync, lstatSync, mkdirSync, openSync, readSync, realpathSync, writeFileSync } from 'node:fs';
import { dirname, join, parse, resolve } from 'node:path';
import { createHash } from 'node:crypto';

const inputPattern = /^inputs\/[A-Za-z0-9_.-]+\.bin$/;
function relativePath(path) {
  if (path !== 'suite.json' && (!inputPattern.test(path) || path.includes('..') || path.length > 240)) throw Error('unsafe suite path');
  return path;
}
function noSymlinkDirectory(path) {
  const absolute = resolve(path);
  let current = parse(absolute).root;
  for (const part of absolute.slice(current.length).split('/').filter(Boolean)) {
    current = join(current, part);
    const stat = lstatSync(current);
    if (!stat.isDirectory() || stat.isSymbolicLink()) throw Error('directory must not contain symlinks');
  }
  if (realpathSync(absolute) !== absolute) throw Error('noncanonical directory');
  return absolute;
}
function sha(data) { return createHash('sha256').update(data).digest('hex'); }
export function reader(directory) {
  const root = noSymlinkDirectory(directory);
  noSymlinkDirectory(join(root, 'inputs'));
  let total = 0;
  return path => {
    relativePath(path);
    const limit = path === 'suite.json' ? 4 * 1024 * 1024 : 16 * 1024 * 1024;
    const fd = openSync(join(root, path), constants.O_RDONLY | constants.O_NOFOLLOW | constants.O_NONBLOCK);
    try {
      const stat = fstatSync(fd);
      if (!stat.isFile() || stat.size > limit || (path !== 'suite.json' && total + stat.size > 64 * 1024 * 1024)) throw Error('suite file size/type limit');
      const buffer = Buffer.alloc(stat.size + 1);
      let length = 0;
      while (length < buffer.length) {
        const n = readSync(fd, buffer, length, buffer.length - length, null);
        if (!n) break;
        length += n;
      }
      const data = buffer.subarray(0, length);
      if (data.length !== stat.size || data.length > limit) throw Error('file changed while reading');
      if (path !== 'suite.json') total += data.length;
      return data;
    } finally { closeSync(fd); }
  };
}
export function writeReference(bridge, directory) {
  const root = resolve(directory);
  noSymlinkDirectory(dirname(root));
  // Never overwrite existing directories/files, including a previous partial run.
  mkdirSync(root);
  mkdirSync(join(root, 'inputs'));
  const records = [];
  bridge.write_reference((path, data) => {
    relativePath(path);
    if (records.some(r => r.path === path)) throw Error('duplicate output path');
    const fd = openSync(join(root, path), constants.O_WRONLY | constants.O_CREAT | constants.O_EXCL | constants.O_NOFOLLOW, 0o600);
    try { writeFileSync(fd, data); } finally { closeSync(fd); }
    records.push({ path, size: data.length, sha256: sha(data) });
  });
  // Invoke the public MoonBit reader and observer, then check every persisted byte.
  const comparisons = JSON.parse(bridge.read_compare(reader(root)));
  const read = reader(root);
  for (const record of records) {
    const data = read(record.path);
    if (data.length !== record.size || sha(data) !== record.sha256) throw Error('readback hash mismatch');
  }
  return { records, comparisons, matches: comparisons.filter(c => c.matches).length, differences: comparisons.filter(c => !c.matches).length };
}
