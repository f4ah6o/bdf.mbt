#!/usr/bin/env python3
"""Verify a complete fresh extraction against the pinned archive, then add wrappers.

Offline, caller-owned filesystem only; concurrent mutation is not supported.
No extraction, download, dependency installation or build is performed here.
"""
import hashlib
import json
import os
import pathlib
import shutil
import sys
import tarfile

if len(sys.argv) != 3:
    raise SystemExit('usage: prepare.py PINNED_ARCHIVE FRESH_EXTRACTED_SOURCE')
here = pathlib.Path(__file__).resolve().parent
archive = pathlib.Path(sys.argv[1])
root = pathlib.Path(sys.argv[2])
pin = json.loads((here / 'upstream.json').read_text())
if hashlib.sha256(archive.read_bytes()).hexdigest() != pin['archive_sha256']:
    raise SystemExit('pinned archive SHA256 mismatch')
if root.is_symlink() or not root.is_dir():
    raise SystemExit('source must be a real directory')
root = root.resolve()
expected = set()
prefix = 'bdf-' + pin['commit']
with tarfile.open(archive, 'r:gz') as source:
    for entry in source:
        path = pathlib.PurePosixPath(entry.name)
        if not path.parts or path.parts[0] != prefix or '..' in path.parts:
            raise SystemExit('unexpected pinned archive path: ' + entry.name)
        relative = pathlib.Path(*path.parts[1:])
        if entry.isdir():
            continue
        if not entry.isfile() or not relative.parts:
            raise SystemExit('unsupported pinned archive entry: ' + entry.name)
        name = relative.as_posix()
        if name in expected:
            raise SystemExit('duplicate archive entry: ' + name)
        expected.add(name)
        target = root / relative
        for parent in (target, *target.parents):
            if parent == root:
                break
            if parent.is_symlink():
                raise SystemExit('source symlink rejected: ' + name)
        if not target.is_file():
            raise SystemExit('missing regular source file: ' + name)
        data = source.extractfile(entry).read()
        if target.stat().st_size != len(data) or target.read_bytes() != data:
            raise SystemExit('pinned source mismatch: ' + name)
actual = set()
for directory, dirs, files in os.walk(root, followlinks=False):
    for name in dirs + files:
        target = pathlib.Path(directory) / name
        if target.is_symlink():
            raise SystemExit('source symlink rejected: ' + str(target.relative_to(root)))
    for name in files:
        target = pathlib.Path(directory) / name
        if not target.is_file():
            raise SystemExit('nonregular source entry rejected')
        actual.add(target.relative_to(root).as_posix())
if actual != expected:
    raise SystemExit('unexpected source files: ' + ', '.join(sorted(actual - expected)))
for name in ('fixtures', 'export', 'outlines', 'bank', 'fallback'):
    if (root / 'cmd' / ('ps-audit-' + name)).exists():
        raise SystemExit('refusing existing wrapper directory: ' + name)
for name in ('fixtures', 'export', 'outlines', 'bank', 'fallback'):
    shutil.copytree(here / 'oracle' / name, root / 'cmd' / ('ps-audit-' + name))
print(f'Verified all {len(expected)} archive files and no extra files; copied five wrappers. No build performed.')
